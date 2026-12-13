#!/usr/bin/env bats
# An unattended create-ticket run stops only for an item of the escalation list the caller's brief gives, and
# settles everything else in the plan. The list itself lives in the atomaut board and reaches the
# skill through the brief, so none of its words are copied here; these checks pin the skill's own wording, and fail if a
# later edit brings back a stop for any question a person could answer.

setup() {
  skill_dir="$(cd "$BATS_TEST_DIRNAME/../skills/create-ticket" && pwd)"
  references="$skill_dir/references"
}

# The lines of `$2` (a file) from the line that is exactly `$1` to the next heading of the same level or higher, or the end.
section() {
  awk -v heading="$1" '
    $0 == heading { inside = 1; level = match($0, /[^#]/) - 1; next }
    inside && /^#+ / { if (match($0, /[^#]/) - 1 <= level) exit }
    inside { print }
  ' "$2"
}

# The text on stdin on one line, so a phrase the file wraps is still found whole.
flat() { tr '\n' ' ' | sed 's/  */ /g'; }

# Fails, naming the first phrase of "$2" onwards that the text "$1" lacks.
assert_phrases() {
  local text="$1" phrase
  shift
  for phrase in "$@"; do
    grep -qF -- "$phrase" <<<"$text" || { echo "missing: $phrase"; return 1; }
  done
}

# Fails, naming the phrase, when any file of the skill still holds it.
refute_phrase() {
  local phrase="$1" hits
  hits="$(for f in $(find "$skill_dir" -type f); do if flat <"$f" | grep -qF -- "$phrase"; then echo "$f"; fi; done)"
  [ -z "$hits" ] || { echo "still present: $phrase"; echo "$hits"; return 1; }
}

@test "SKILL.md ends an unattended run only for a question on the escalation list, in both forms" {
  local text
  text="$(flat <"$skill_dir/SKILL.md")"
  assert_phrases "$text" "A question on the escalation list ends the run" "\`**Escalation:** <id>\`" "The board refuses a \`QUESTION.md\` for it" "A question on the escalation list ends the run before Step 9"
  refute_phrase "A question only a person can answer ends the run"
}

@test "SKILL.md says an unattended grill settles every other question in the plan, taking the recommended option" {
  local text
  text="$(flat <"$skill_dir/SKILL.md")"
  assert_phrases "$text" "settled in the plan, taking the option you would" "recorded under \"Decisions made without a person\"" "Any other question is not one only a person can answer: settle it in the"
}

@test "SKILL.md no longer says a ticket with an open line is held back from the board" {
  refute_phrase "is held back until a Grill settles it"
  refute_phrase "The board holds such a ticket back from a worker"
}

@test "grill-session.md's Unattended section stops only at the escalation list and takes the recommended option" {
  local text
  text="$(section "## Unattended" "$references/grill-session.md" | flat)"
  assert_phrases "$text" "Settle every question yourself, and where you would have recommended an option, take it" "Stop only at an item of the escalation list" "starting with" "**Escalation:** <id>" "A \`QUESTION.md\` for anything else is refused" "A \`Product:\` bullet is no defect"
}

@test "grill-session.md has the planner settle a screen's behaviour, each decision with its reason" {
  local text
  text="$(section "## Unattended" "$references/grill-session.md" | flat)"
  assert_phrases "$text" "\`**Behaviour:** settled by the planner\`" "what the person sees, what each control does, and what happens on an empty and a failed state" "The board refuses the plan of such"
}

@test "grill-session.md ranks the ticket's Decisions over the plan and the planner's own preference" {
  section "## Unattended" "$references/grill-session.md" | flat | grep -qF "The ticket's Decisions were made by a person and win over the plan and over your preference"
}

@test "the skill no longer says never to answer a product or design decision, or that a Product bullet is a defect" {
  refute_phrase "never answer a product or design decision"
  refute_phrase "A \`Product:\` bullet is a defect"
  refute_phrase "an unattended grill never speaks for the person"
  refute_phrase "a worker may not settle a product decision itself"
}

@test "plan-attachment.md starts every QUESTION.md with the Escalation line, and names the item of the two refusals it keeps" {
  local text
  text="$(section "## An unattended run" "$references/plan-attachment.md" | flat)"
  assert_phrases "$text" "**\`QUESTION.md\` is for the escalation list only.**" "The file's first line is \`**Escalation:** <id>\`" "The board refuses a" "starting \`**Escalation:** contradicts\`" "starting \`**Escalation:** discard\`"
}

@test "every id the skill names is one of the escalation list's seven" {
  # The ids are the atomaut board's (its escalation list). A rename there must come here too.
  local id
  while IFS= read -r id; do
    case "$id" in
      outward|access|discard|frozen|legal|reserved|contradicts|"<id>") ;;
      *) echo "not on the list: $id"; return 1 ;;
    esac
  done < <(grep -rhoE '\*\*Escalation:\*\* [A-Za-z<>-]+' "$skill_dir" | sed 's/^\*\*Escalation:\*\* //' | sort -u)
  # A skill that names no id at all would pass the loop above.
  grep -rqE '\*\*Escalation:\*\* (contradicts|discard)' "$skill_dir"
}

@test "plan-attachment.md's plan template has a Behaviour section for the planner's form, before Paths" {
  local template headings
  template="$(awk '/^## Plan template$/ { seen = 1; next } seen && /^```/ { if (inside) exit; inside = 1; next } inside { print }' "$references/plan-attachment.md")"
  grep -qxF "## Behaviour" <<<"$template"
  grep -qF "Start with the line \`**Behaviour:** settled by the planner\`" <<<"$template"
  headings="$(grep -E '^## ' <<<"$template")"
  [ "$(grep -n '^## Behaviour$' <<<"$headings" | cut -d: -f1)" -lt "$(grep -n '^## Paths$' <<<"$headings" | cut -d: -f1)" ]
  [ "$(grep -n '^## Decisions made without a person$' <<<"$headings" | cut -d: -f1)" -lt "$(grep -n '^## Behaviour$' <<<"$headings" | cut -d: -f1)" ]
}

@test "ticket-format.md keeps the planner's behaviour line out of a ticket's description" {
  local text
  text="$(section "## Lines the board reads" "$references/ticket-format.md" | flat)"
  assert_phrases "$text" "\`**Behaviour:** settled by the planner\` in the plan, not in the ticket" "Never write that line in a ticket's description"
}

@test "a Goal that fits nothing is settled by an unattended create, not a stop" {
  local text
  text="$(section "## Pick the Goal" "$references/goals.md" | flat)"
  assert_phrases "$text" "take the Goal that comes closest" "under \"Decisions made without a person\""
  refute_phrase "end the run before Step 9 with the question"
}

@test "grill-session.md names contradicts for a ticket decision the plan cannot follow, and settles everything when the brief gives no list" {
  local text
  text="$(section "## Unattended" "$references/grill-session.md" | flat)"
  assert_phrases "$text" "is the \`contradicts\` item" "If the brief gives no list, no question is an item: settle every one"
}

@test "an unattended create files its ticket without the Behaviour line, and records its answers with their reason" {
  assert_phrases "$(section "## Lines the board reads" "$references/ticket-format.md" | flat)" "An unattended create is no exception: it files the ticket without that line"
  assert_phrases "$(section "## An unattended create" "$references/plan-attachment.md" | flat)" "with the answer and its reason"
  refute_phrase "answer and its evidence"
}
