#!/usr/bin/env bats
# A ticket's Done-when is written in two parts, so a line that needs a released version, a person's secrets or a live machine is not a merge
# condition, and an unattended run refuses to plan a ticket whose merge conditions need one. The rules live in two reference files, so these checks fail
# if a later edit drops a heading the board quotes, or the refusal.

setup() {
  references="$(cd "$BATS_TEST_DIRNAME/../skills/create-ticket/references" && pwd)"
}

# The lines of `$2` (a file) from the line that is exactly `$1` to the next heading of the same level or higher, or the end.
section() {
  awk -v heading="$1" '
    $0 == heading { inside = 1; level = match($0, /[^#]/) - 1; next }
    inside && /^#+ / { if (match($0, /[^#]/) - 1 <= level) exit }
    inside { print }
  ' "$2"
}

@test "ticket-format.md has a Done-when section with the two headings spelled exactly" {
  grep -qxF "## Done-when" "$references/ticket-format.md"
  section "## Done-when" "$references/ticket-format.md" | grep -qxF "### Before merge"
  section "## Done-when" "$references/ticket-format.md" | grep -qxF "### After merge (who runs it)"
}

@test "ticket-format.md says a Before-merge line never needs a released version, a person's secrets or a live machine, and that nothing to prove after merge is written None." {
  local text
  text="$(section "## Done-when" "$references/ticket-format.md")"
  local phrase
  for phrase in "never needs a released version, a person's secrets or a live machine" "writes \`None.\` under After merge" "names who runs it" "stand-in check"; do
    grep -qF -- "$phrase" <<<"$text" || { echo "missing: $phrase"; return 1; }
  done
}

@test "plan-attachment.md's plan template has a Done-when section in the same two parts, after Out of scope" {
  local template
  # The template is the fenced block under its heading: its own `##` headings are inside the fence, so the fence ends it, not the next heading.
  template="$(awk '/^## Plan template$/ { seen = 1; next } seen && /^```/ { if (inside) exit; inside = 1; next } inside { print }' "$references/plan-attachment.md")"
  grep -qxF "## Done-when" <<<"$template"
  grep -qxF "### Before merge" <<<"$template"
  grep -qxF "### After merge (who runs it)" <<<"$template"
  local headings
  headings="$(grep -E '^## ' <<<"$template")"
  [ "$(grep -n '^## Out of scope$' <<<"$headings" | cut -d: -f1)" -lt "$(grep -n '^## Done-when$' <<<"$headings" | cut -d: -f1)" ]
}

@test "plan-attachment.md's unattended run refuses a plan whose merge conditions need a released version, a person's secrets or a live machine, and writes QUESTION.md with the split" {
  local text
  text="$(section "## An unattended run" "$references/plan-attachment.md")"
  local phrase
  for phrase in "refused when a merge condition cannot be met before merge" "a released" "a person's secrets" "a live machine" "write no plan" "\`QUESTION.md\`" "the line under After merge with who would run it" "the stand-in check under Before merge" "a person decides"; do
    grep -qF -- "$phrase" <<<"$text" || { echo "missing: $phrase"; return 1; }
  done
}

@test "plan-attachment.md's refusal leaves alone a line the branch can prove with no released version, secret or live machine" {
  section "## An unattended run" "$references/plan-attachment.md" | grep -qF "is not refused"
}
