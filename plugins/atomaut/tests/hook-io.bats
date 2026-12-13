#!/usr/bin/env bats
# Unit tests for scripts/hook-io.mjs: how every hook writes its result, and what a hook does when it
# fails. Each failure case is paired with the case that does not fail, because a handler that has
# stopped running passes an "allowed" assertion too.

load helpers/repo

SCRIPTS="$(cd "$(dirname "$BATS_TEST_FILENAME")/../scripts" && pwd)"

# fake_hook <mode> <body> -- a hook script that arms <mode> and then runs <body>.
fake_hook() {
  local file="$BATS_TEST_TMPDIR/fake-gate.mjs"
  printf "import { emit, readHookInput } from '%s/hook-io.mjs'\nconst input = readHookInput('%s')\n%s\n" \
    "$SCRIPTS" "$1" "$2" >"$file"
  printf '%s' "$file"
}

@test "emit writes all of a large result to a pipe that reads slowly" {
  # process.stdout.write to a pipe is asynchronous on macOS, and exiting right after it cut the JSON.
  hook=$(fake_hook gate "emit({ decision: 'block', reason: 'x'.repeat(500000) })")
  run bash -c 'printf "{}" | node "$1" | (sleep 1; wc -c)' _ "$hook"
  [ "$status" -eq 0 ]
  [ "$(printf '%s' "$output" | tr -d ' ')" -gt 500000 ]
}

@test "a gate that throws blocks the first stop and allows the retry, saying why" {
  hook=$(fake_hook gate "throw new Error('boom')")
  run bash -c 'printf "%s" "$2" | node "$1"' _ "$hook" '{"stop_hook_active":false}'
  [ "$status" -eq 2 ]
  [[ "$output" == *'fake-gate failed: boom'* ]] || false
  run bash -c 'printf "%s" "$2" | node "$1"' _ "$hook" '{"stop_hook_active":true}'
  [ "$status" -eq 0 ]
  [[ "$output" == *'"systemMessage":"atomaut: fake-gate failed: boom"'* ]] || false
}

@test "a module that fails to load refuses the guarded command" {
  # Node links static imports before it runs any code, so a load error used to exit 1 before a
  # handler existed, and exit 1 lets the command run. A guard loads its modules after readHookInput.
  printf 'this is not javascript (\n' >"$BATS_TEST_TMPDIR/broken.mjs"
  hook=$(fake_hook guard "await import('$BATS_TEST_TMPDIR/broken.mjs')")
  run bash -c 'printf "%s" "$2" | node "$1"' _ "$hook" '{"tool_input":{"command":"npm test"},"cwd":"/"}'
  [ "$status" -eq 2 ]
  [[ "$output" == *'fake-gate failed'* ]] || false
  hook=$(fake_hook guard "emit({ suppressOutput: true })")
  run bash -c 'printf "%s" "$2" | node "$1"' _ "$hook" '{"tool_input":{"command":"npm test"},"cwd":"/"}'
  [ "$status" -eq 0 ]
}

@test "git in a folder that does not exist says so, rather than blaming a missing git" {
  run node --input-type=module -e "
    import { git } from '$SCRIPTS/repo.mjs'
    try { git(['status'], '$BATS_TEST_TMPDIR/gone') } catch (error) { console.log(error.message) }"
  [[ "$output" == *'the folder does not exist'* ]] || false
}
