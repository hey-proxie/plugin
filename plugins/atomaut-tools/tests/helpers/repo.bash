#!/usr/bin/env bash
# What the guard's suite needs: a way to run a hook on a payload, and checks on what it wrote.

# shellcheck source=SCRIPTDIR/git-env.bash
source "$(dirname "${BASH_SOURCE[0]}")/git-env.bash"

# run_hook <hook.mjs> <json> -- feed a hook its stdin payload, capture stdout.
run_hook() {
  local hook="$1" payload="$2"
  printf '%s' "$payload" | node "$(dirname "${BATS_TEST_FILENAME}")/../hooks/$hook"
}

# has <text> / lacks <text> -- substring checks on $output. Functions, not bare [[ ]]: a failing
# [[ ]] in the middle of a test does not fail it under bash 3.2, which macOS ships.
# shellcheck disable=SC2154 # $output is set by bats' `run`.
has() { [[ "$output" == *"$1"* ]] || {
  echo "expected output to contain: $1" >&2
  return 1
}; }
# shellcheck disable=SC2154
lacks() { [[ "$output" != *"$1"* ]] || {
  echo "expected output not to contain: $1" >&2
  return 1
}; }
