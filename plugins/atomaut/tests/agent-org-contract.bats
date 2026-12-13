#!/usr/bin/env bats
# The board contract in plugin.json's metadata.agentOrg. The atomaut board runs the skills the
# contract names, and Claude Code namespaces every skill under the plugin's own name, so each name must
# be this plugin's and must point at a skill it ships. No skill may name a sibling under another namespace.

setup() {
  PLUGIN="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  MANIFEST="$PLUGIN/.claude-plugin/plugin.json"
}

@test "every skill the contract names exists in the plugin" {
  local name skill missing=()
  # Without a contract, the loop below would run zero times and pass, so the contract must name some.
  [ "$(jq -r '.metadata.agentOrg.provides | length' "$MANIFEST")" -gt 0 ]
  name="$(jq -r '.name' "$MANIFEST")"
  while IFS= read -r skill; do
    [ "${skill%%:*}" = "$name" ] || { echo "not namespaced by $name: $skill"; return 1; }
    [ -f "$PLUGIN/skills/${skill#*:}/SKILL.md" ] || missing+=("$skill")
  done < <(jq -r '.metadata.agentOrg.provides[].skill' "$MANIFEST")
  printf 'missing: %s\n' "${missing[@]}"
  [ "${#missing[@]}" -eq 0 ]
}

@test "every namespaced reference to one of the plugin's skills uses the plugin's own name" {
  local name skill wrong=()
  name="$(jq -r '.name' "$MANIFEST")"
  [ -d "$PLUGIN/skills" ]
  for skill in "$PLUGIN"/skills/*/; do
    skill="$(basename "$skill")"
    while IFS= read -r ref; do
      [ "${ref%%:*}" = "$name" ] || wrong+=("$ref")
    done < <(grep -rhoE "[A-Za-z0-9_-]+:$skill([^A-Za-z0-9_-]|\$)" "$PLUGIN/skills" "$PLUGIN/README.md" | sed -E 's/[^A-Za-z0-9_:-]$//')
  done
  printf 'wrong namespace: %s\n' "${wrong[@]}"
  [ "${#wrong[@]}" -eq 0 ]
}
