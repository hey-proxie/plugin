#!/usr/bin/env bash
# Synthetic repo fixtures for the hook suites.
#
# The hooks resolve their repo by walking up from the edited file until they find
# .claude/clean-code-gate, and read git state with `git diff` from that
# root. So a fixture has to be a real git repo, not a bare directory tree -- a
# tree with no .git makes every gate return "nothing changed", which is
# indistinguishable from passing and is exactly the failure these tests exist to
# catch.
#
# Deliberately synthetic rather than pointed at real checkouts: those drift, and a
# test whose expectations move when someone edits an unrelated repo is worse than
# no test.

# shellcheck source=SCRIPTDIR/git-env.bash
source "$(dirname "${BASH_SOURCE[0]}")/git-env.bash"

# Absolute path to the hooks directory under test.
hooks_dir() {
  (cd "$(dirname "${BATS_TEST_FILENAME}")/../hooks" && pwd)
}

# opt_in <dir> -- write the opt-in marker the Clean Code hooks walk up to find.
opt_in() {
  local root="$1"
  mkdir -p "$root/.claude"
  : >"$root/.claude/clean-code-gate"
}

# run_hook <hook.mjs> <json> -- feed a hook its stdin payload, capture stdout.
run_hook() {
  local hook="$1" payload="$2"
  printf '%s' "$payload" | node "$(hooks_dir)/$hook"
}

# transcript <dir> <text> -- a stand-in transcript file. The gates read it plus
# last_assistant_message, because transcript_path lags behind the live turn.
transcript() {
  local root="$1" text="$2"
  printf '%s\n' "$text" >"$root/transcript.jsonl"
  printf '%s' "$root/transcript.jsonl"
}

# new_ts_repo <dir> -- a git repo for the Clean Code gate.
#
# isCleanCodeSource is /^src\/.*\.(ts|tsx)$/ minus src/gen/, so the fixture keeps
# two files with different roles: service.ts collects candidates, and
# widget/index.ts exists because untestedExports only looks at index files.
# service.ts gets a colocated test so its own exports never trip that check and
# muddy a candidate assertion.
new_ts_repo() {
  local root="$1"
  mkdir -p "$root/src/thing" "$root/src/widget"
  printf '{\n  "name": "fixture"\n}\n' >"$root/package.json"
  git -C "$root" init --quiet --initial-branch=main
  git -C "$root" config user.email fixture@example.com
  git -C "$root" config user.name Fixture
  cat >"$root/src/thing/service.ts" <<'TS'
export function total(values: number[]) {
  return values.reduce((sum, value) => sum + value, 0)
}
TS
  printf 'test("total", () => {})\n' >"$root/src/thing/service.test.ts"
  printf 'export const widget = 1\n' >"$root/src/widget/index.ts"
  # The Clean Code hooks resolve their repo with findRepoRoot, which looks for
  # .claude/clean-code-gate. Without it the gate allows everything, and every
  # block-assertion in the suite passes for the wrong reason.
  opt_in "$root"
  git -C "$root" add -A
  git -C "$root" commit --quiet -m 'initial'
}

# append_source <dir> <relpath> <line> -- append one line and print its line
# number. Dispositions are matched to candidates BY LINE, so a test that
# hardcodes the number breaks the moment the fixture grows a line.
append_source() {
  local root="$1" rel="$2" line="$3"
  printf '%s\n' "$line" >>"$root/$rel"
  awk 'END { print NR }' "$root/$rel"
}

# tool_use <name> <path> -- one transcript line in the real JSONL shape.
#
# The Stop gate reads tool CALLS rather than scanning for
# `"file_path"`: a bare `{"file_path": ...}` line records neither who touched the
# file nor whether they changed it, so a fixture using one is asserting against a
# turn that, as far as the gates can tell, did nothing.
tool_use() {
  NAME="$1" FP="$2" python3 -c '
import json, os
print(json.dumps({"message": {"content": [
    {"type": "tool_use", "name": os.environ["NAME"], "input": {"file_path": os.environ["FP"]}}
]}}))'
}

# bash_tool_use <command> -- a Bash tool call, for edits that leave no file_path.
bash_tool_use() {
  CMD="$1" python3 -c '
import json, os
print(json.dumps({"message": {"content": [
    {"type": "tool_use", "name": "Bash", "input": {"command": os.environ["CMD"]}}
]}}))'
}

# finish_branch <dir> -- commit the worktree on a feature branch, with origin/HEAD at the base.
#
# Models a branch whose work is done: nothing uncommitted, yet `origin/HEAD...HEAD`
# still holds the change. Without an origin/HEAD the gates diff against `HEAD`, which
# sees only the worktree, so a fixture lacking this cannot reproduce a finished
# branch at all and every "not gated on it" assertion would pass vacuously.
finish_branch() {
  local root="$1"
  if [ -z "$(git -C "$root" status --porcelain)" ]; then
    echo "finish_branch: nothing to commit in $root; make the edit first" >&2
    return 1
  fi
  git -C "$root" update-ref refs/remotes/origin/main "$(git -C "$root" rev-parse HEAD)"
  git -C "$root" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main
  git -C "$root" checkout --quiet -b feature
  git -C "$root" add -A
  git -C "$root" commit --quiet -m 'finished work'
}

# hook_feedback <text> -- the transcript entry Claude Code writes when a Stop hook
# blocks: a meta user message whose text opens with "Stop hook feedback:".
# Not ASCII-escaped, because Claude Code writes the transcript with raw characters
# and the Clean Code template carries an em-dash a parser has to match.
hook_feedback() {
  TEXT="$1" python3 -c '
import json, os
print(json.dumps({"type": "user", "isMeta": True, "message": {"role": "user", "content": "Stop hook feedback:\n" + os.environ["TEXT"]}}, ensure_ascii=False))'
}

# new_monorepo_app <dir> <app> -- a git repo with one app at apps/<app>, and the map in that app.
#
# The monorepo layout: the root holds no marker, no src/ and the git repo. The app holds the marker,
# and its paths are relative to the app. Git then reports a changed file as apps/<app>/src/..., which
# is the path shape that single-app fixtures never produce. The app has a service and a widget for the
# Clean Code gate.
new_monorepo_app() {
  local root="$1" app="$2"
  local dir="$root/apps/$app"
  mkdir -p "$dir/src/thing" "$dir/src/widget"
  printf '{\n  "name": "%s"\n}\n' "$app" >"$dir/package.json"
  printf 'node_modules/\n' >"$root/.gitignore"
  git -C "$root" init --quiet --initial-branch=main
  git -C "$root" config user.email fixture@example.com
  git -C "$root" config user.name Fixture
  printf 'export function total(values: number[]) {\n  return values.reduce((sum, value) => sum + value, 0)\n}\n' \
    >"$dir/src/thing/service.ts"
  printf 'test("total", () => {})\n' >"$dir/src/thing/service.test.ts"
  printf 'export const widget = 1\n' >"$dir/src/widget/index.ts"
  opt_in "$dir"
  git -C "$root" add -A
  git -C "$root" commit --quiet -m 'initial'
}

# stop_payload <cwd> <transcript> <message> -- the Stop hook's stdin payload.
stop_payload() {
  CWD="$1" TP="$2" MSG="$3" python3 -c '
import json, os
print(json.dumps({
    "stop_hook_active": False,
    "transcript_path": os.environ["TP"],
    "cwd": os.environ["CWD"],
    "last_assistant_message": os.environ["MSG"],
}))'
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
