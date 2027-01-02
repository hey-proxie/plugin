#!/usr/bin/env bats
# What a ticket session gets. It enables `atomaut` alone, so a skill or a hook costs it nothing only
# when it lives in `atomaut-tools`, and that plugin has to work installed on its own.

setup() {
  REPOSITORY="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)"
  ATOMAUT="$REPOSITORY/plugins/atomaut"
  TOOLS="$REPOSITORY/plugins/atomaut-tools"
}

skills_of() { (cd "$1/skills" && printf '%s ' */ | tr -d '/'); }

@test "atomaut ships the four skills a ticket session uses, and atomaut-tools the other two" {
  [ "$(skills_of "$ATOMAUT")" = "clean-code-review create-ticket domain-modeling grilling " ]
  [ "$(skills_of "$TOOLS")" = "tool-playwright-cli tool-promote-memory " ]
}

@test "the memory triage guard is wired in atomaut-tools and not in atomaut" {
  [ "$(jq '[.. | .args? // empty | .[] | select(test("memory-triage"))] | length' "$ATOMAUT/hooks/hooks.json")" -eq 0 ]
  [ "$(jq -r '.hooks.PreToolUse[] | select(.matcher == "Bash|ExitWorktree") | .hooks[].args[]' "$TOOLS/hooks/hooks.json")" \
    = '${CLAUDE_PLUGIN_ROOT}/hooks/memory-triage-guard.mjs' ]
}

@test "the marketplace lists each plugin under the name and folder its manifest has" {
  local plugin
  for plugin in atomaut atomaut-tools; do
    [ "$(jq -r .name "$REPOSITORY/plugins/$plugin/.claude-plugin/plugin.json")" = "$plugin" ]
    [ "$(jq -r --arg name "$plugin" '.plugins[] | select(.name == $name).source' \
      "$REPOSITORY/.claude-plugin/marketplace.json")" = "./plugins/$plugin" ]
  done
}

@test "every namespaced reference to a skill names the plugin that ships it" {
  local folder owner skill ref wrong=()
  for folder in "$REPOSITORY"/plugins/*/skills/*/; do
    skill="$(basename "$folder")"
    owner="$(basename "$(dirname "$(dirname "$folder")")")"
    while IFS= read -r ref; do
      [ "${ref%%:*}" = "$owner" ] || wrong+=("$ref")
    done < <(grep -rhoE "[A-Za-z0-9_-]+:$skill([^A-Za-z0-9_-]|\$)" "$REPOSITORY/plugins" --exclude='*.bats' |
      sed -E 's/[^A-Za-z0-9_:-]$//')
  done
  printf 'wrong namespace: %s\n' "${wrong[@]}"
  [ "${#wrong[@]}" -eq 0 ]
}

@test "the files atomaut-tools copies from atomaut are the same files" {
  local copy
  for copy in scripts/hook-io.mjs scripts/repo.mjs tests/helpers/git-env.bash; do
    cmp "$ATOMAUT/$copy" "$TOOLS/$copy"
  done
}

@test "atomaut-tools' guard loads with no other plugin beside it" {
  cp -R "$TOOLS" "$BATS_TEST_TMPDIR/installed"
  run node "$BATS_TEST_TMPDIR/installed/hooks/memory-triage-guard.mjs" <<<'{"tool_name":"Bash","tool_input":{"command":"ls"}}'
  [ "$status" -eq 0 ]
  [ "$output" = '{"suppressOutput":true}' ]
}

@test "a relative link in a plugin stays inside it, because an installed plugin has nothing beside it" {
  local plugin file target outside=()
  for plugin in "$REPOSITORY"/plugins/*/; do
    while IFS= read -r file; do
      while IFS= read -r target; do
        target="$(cd "$(dirname "$file")" && realpath -q "$target")" && [[ "$target/" == "$plugin"* ]] ||
          outside+=("${file#"$REPOSITORY"/}")
      done < <(grep -ohE '\]\((\.\./|[A-Za-z0-9_-]+[./])[^)#: ]*' "$file" | sed 's/^](//')
    done < <(find "$plugin" -name '*.md')
  done
  printf 'leaves its plugin, or is broken: %s\n' "${outside[@]}"
  [ "${#outside[@]}" -eq 0 ]
}
