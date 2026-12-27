#!/usr/bin/env bats
# The unattended create form of create-ticket. Its rules live in SKILL.md, plan-attachment.md and the
# trigger evals, so these checks fail if a later edit drops the form or its wording.

setup() {
  skill_dir="$(cd "$BATS_TEST_DIRNAME/../skills/create-ticket" && pwd)"
}

@test "SKILL.md states the unattended create form and its rules" {
  local phrase
  for phrase in "An unattended create" "Steps 1 to 11 run" "No status move" "before Step 9" "Decisions made without a person"; do
    grep -qF "$phrase" "$skill_dir/SKILL.md" || { echo "missing: $phrase"; return 1; }
  done
}

@test "SKILL.md allowed-tools names mcp__linear__CreateIssue" {
  awk 'NR > 1 && /^---$/ { exit } NR > 1' "$skill_dir/SKILL.md" | grep -qxF "  - mcp__linear__CreateIssue"
}

@test "plan-attachment.md has the unattended create section and the decisions section" {
  grep -qxF "## An unattended create" "$skill_dir/references/plan-attachment.md"
  grep -qF "Decisions made without a person" "$skill_dir/references/plan-attachment.md"
}

@test "trigger-evals.json parses and has an unattended ticket-filing entry" {
  local evals="$skill_dir/evals/trigger-evals.json"
  if command -v jq >/dev/null 2>&1; then
    jq -e 'map(.query) | any(contains("unattended: file a ticket"))' "$evals" >/dev/null
  else
    python3 -I -c '
import json, sys
queries = [entry["query"] for entry in json.load(open(sys.argv[1]))]
sys.exit(0 if any("unattended: file a ticket" in q for q in queries) else 1)
' "$evals"
  fi
}

@test "SKILL.md says the grill settles every decision and writes the behaviour pass into the ticket" {
  local phrase
  for phrase in "The grill settles every decision" "No line of the ticket's Acceptance, Done-when or Open-check may" "Work that changes a screen also gets a behaviour pass"; do
    grep -qF "$phrase" "$skill_dir/SKILL.md" || { echo "missing: $phrase"; return 1; }
  done
}

@test "grill-session.md settles every decision, and tags each unattended decision Technical or Product" {
  local phrase
  for phrase in "## Every decision is settled" "**Behaviour:** settled" "Each bullet starts \`Technical:\` or \`Product:\`" "A \`Product:\` bullet is no defect"; do
    grep -qF "$phrase" "$skill_dir/references/grill-session.md" || { echo "missing: $phrase"; return 1; }
  done
}

@test "ticket-format.md names the three lines the board reads, exactly as the board matches them" {
  local line
  for line in '`**Screen:** yes`' '`**Decisions:** settled`' '`**Behaviour:** settled`'; do
    grep -qF "$line" "$skill_dir/references/ticket-format.md" || { echo "missing: $line"; return 1; }
  done
}

@test "plan-attachment.md allows a Product bullet in the decisions section" {
  grep -qF "A \`Product:\` bullet is no defect" "$skill_dir/references/plan-attachment.md"
}
