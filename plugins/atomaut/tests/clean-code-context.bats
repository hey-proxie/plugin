#!/usr/bin/env bats
# Behavior tests for clean-code-context.mjs -- the PreToolUse Clean Code lens.
#
# Advisory only: it picks one of three lenses from
# the path, optionally appends the concurrency lens from the content, and always
# sends the calibration block. It must never block.
#
# The calibration assertions are not padding. Its own comment says that without
# it "the rest reads as a checklist, and a checklist applied to this book
# produces exactly the over-decomposition its own appendix argues against" --
# so shipping the lens without the calibration would be a real regression.

load helpers/repo

setup() {
  REPO="$BATS_TEST_TMPDIR/repo"
  new_ts_repo "$REPO"
}

# lens <relpath> [content] -- run the advisory for a path in the fixture repo.
# The absolute path is composed in bash and passed as one variable: an f-string
# nesting quotes inside `python3 -c` is a syntax error, and the failure mode is
# every case going quiet, which reads exactly like the hook staying silent.
lens() {
  local abs="$REPO/$1" content="${2-}"
  local payload
  payload=$(
    ABS="$abs" CONTENT="$content" python3 -c '
import json, os
print(json.dumps({
    "tool_name": "Edit",
    "tool_input": {"file_path": os.environ["ABS"], "new_string": os.environ["CONTENT"]},
}))'
  )
  run run_hook clean-code-context.mjs "$payload"
  [ "$status" -eq 0 ]
}

@test "never emits a block decision" {
  lens src/thing/service.ts
  [[ "$output" != *'"decision"'* ]]
}

@test "no file_path: silent" {
  run run_hook clean-code-context.mjs '{"tool_name":"Edit","tool_input":{}}'
  [ "$status" -eq 0 ]
  [ "$output" = '{"suppressOutput":true}' ]
}

@test "un-adopted repo: silent, and the same file fires once adopted" {
  rm -rf "$REPO/.claude"
  lens src/thing/service.ts
  [ "$output" = '{"suppressOutput":true}' ]
  opt_in "$REPO"
  lens src/thing/service.ts
  [[ "$output" == *"Clean Code lens for src/thing/service.ts"* ]]
}

@test "generated source is excluded, ordinary source is not" {
  lens src/gen/api.ts
  [ "$output" = '{"suppressOutput":true}' ]
  lens src/thing/api.ts
  [[ "$output" == *"Clean Code lens"* ]]
}

@test "non-TypeScript source is not clean-code source" {
  lens src/thing/script.js
  [ "$output" = '{"suppressOutput":true}' ]
}

@test "a test file gets the Testing lens" {
  lens src/thing/service.test.ts
  [[ "$output" == *"Testing"* ]]
}

@test "a boundary directory gets the Boundaries and design lens" {
  for dir in contract queries utils; do
    lens "src/thing/$dir/index.ts"
    [[ "$output" == *"Boundaries and design"* ]]
    [[ "$output" == *"Dependency Rule"* ]]
  done
}

@test "ordinary source gets the Functions, naming and comments lens" {
  lens src/thing/service.ts
  [[ "$output" == *"Functions, naming and comments"* ]]
}

@test "the concurrency lens is appended only when the content warrants it" {
  lens src/thing/service.ts 'export const total = (v: number[]) => v.length'
  [[ "$output" != *"concurrency lens applies"* ]]
  lens src/thing/service.ts 'export const load = async () => await fetch("/x")'
  [[ "$output" == *"concurrency lens applies"* ]]
}

@test "shared mutable state also triggers the concurrency lens" {
  lens src/thing/service.ts 'const cache = new Map()'
  [[ "$output" == *"concurrency lens applies"* ]]
}

@test "the calibration is always sent, whichever lens fired" {
  for rel in src/thing/service.test.ts src/thing/queries/index.ts src/thing/service.ts; do
    lens "$rel"
    [[ "$output" == *"applies with judgment, not as a checklist"* ]]
    [[ "$output" == *"Over-decomposition is a demonstrated failure"* ]]
  done
}

@test "the disposition format the gate will ask for is handed over up front" {
  lens src/thing/service.ts
  [[ "$output" == *"fixed|keeping|n/a"* ]]
}

@test "an error in the hook allows the edit and tells the person" {
  run run_hook clean-code-context.mjs '{"tool_name":"Edit","tool_input":{"file_path":5}}'
  [ "$status" -eq 0 ]
  [[ "$output" == *'"systemMessage":"atomaut: clean-code-context failed'* ]] || false
}
