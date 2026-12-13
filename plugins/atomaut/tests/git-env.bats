#!/usr/bin/env bats
# The test harness itself. A suite run from a git hook or `rebase --exec` inherits GIT_DIR, and a
# fixture's `git init` then writes into the repo running the tests. helpers/git-env.bash clears it.

load helpers/git-env

@test "every suite that runs git, in every plugin, clears the inherited git environment first" {
  local root missing=()
  root="$(cd "$(dirname "$BATS_TEST_FILENAME")/../../.." && pwd)"
  for suite in "$root"/plugins/*/tests/*.bats; do
    grep -vE '^[[:space:]]*#' "$suite" | grep -qE '(^|[[:space:];&|(])git[[:space:]]' || continue
    grep -qE '^load helpers/(git-env|repo)$' "$suite" || missing+=("${suite#"$root"/}")
  done
  printf 'missing: %s\n' "${missing[@]}"
  [ "${#missing[@]}" -eq 0 ]
}

@test "git-env.bash clears every variable git lists, so a fixture cannot reach the outer repo" {
  local decoy="$BATS_TEST_TMPDIR/decoy"
  git init --quiet "$decoy"
  run env GIT_DIR="$decoy/.git" GIT_CONFIG_PARAMETERS="'user.name=Leaked'" bash -c \
    'source "$1/git-env.bash" && git init --quiet "$2" && git -C "$2" config user.name' \
    _ "$(dirname "$BATS_TEST_FILENAME")/helpers" "$BATS_TEST_TMPDIR/fixture"
  [[ "$output" != *Leaked* ]] || false
  [ -d "$BATS_TEST_TMPDIR/fixture/.git" ]
  [ -z "$(git -C "$decoy" config --local --get user.name)" ]
}

@test "the git-env helpers of every plugin are the same file" {
  local root first helper
  root="$(cd "$(dirname "$BATS_TEST_FILENAME")/../../.." && pwd)"
  first="$root/plugins/atomaut/tests/helpers/git-env.bash"
  for helper in "$root"/plugins/*/tests/helpers/git-env.bash; do
    cmp "$first" "$helper"
  done
}
