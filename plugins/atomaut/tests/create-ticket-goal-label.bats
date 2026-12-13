#!/usr/bin/env bats
# create-ticket files with the Goal label, from the live Goal group. These checks fail if a later edit
# brings the vendored Bucket framework back, or drops the Goal step's live-list and verbatim checks.

setup() {
  plugin_root="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  skill_dir="$plugin_root/skills/create-ticket"
  self="$(basename "$BATS_TEST_FILENAME")"
}

@test "nothing in the plugin names Bucket, except this file" {
  # grep exits 1 for no match, 0 for a match and 2 for an unreadable tree, so only 1 passes.
  run grep -rIil --exclude="$self" bucket "$plugin_root"
  [ "$status" -eq 1 ]
}

@test "the vendored Bucket framework is gone" {
  [ ! -e "$plugin_root/references/bucket-framework.md" ]
}

@test "skills/create-ticket/references/goals.md exists and says how to pick the Goal" {
  local phrase
  for phrase in "# Goal labels" "includeGroups: true" "## Pick the Goal"; do
    grep -qF "$phrase" "$skill_dir/references/goals.md" || { echo "missing: $phrase"; return 1; }
  done
}

@test "SKILL.md Step 7 reads the Goal group live and checks the chosen name verbatim" {
  local phrase
  for phrase in "The Goal label is mandatory on every ticket" "includeGroups: true" "under the \`Goal\` parent" "references/goals.md"; do
    grep -qF "$phrase" "$skill_dir/SKILL.md" || { echo "missing: $phrase"; return 1; }
  done
}

@test "trigger-evals.json files parse, and the create-ticket eval names the goal label" {
  local evals="$skill_dir/evals/trigger-evals.json"
  local grilling="$plugin_root/skills/grilling/evals/trigger-evals.json"
  if command -v jq >/dev/null 2>&1; then
    jq -e . "$evals" >/dev/null
    jq -e . "$grilling" >/dev/null
    jq -e 'map(.query) | any(contains("right goal label"))' "$evals" >/dev/null
  else
    python3 -I -c '
import json, sys
json.load(open(sys.argv[2]))
queries = [entry["query"] for entry in json.load(open(sys.argv[1]))]
sys.exit(0 if any("right goal label" in q for q in queries) else 1)
' "$evals" "$grilling"
  fi
}
