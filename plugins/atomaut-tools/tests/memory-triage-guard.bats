#!/usr/bin/env bats
# Behaviour tests for memory-triage-guard.mjs -- the PreToolUse guard on Bash and ExitWorktree that
# stops `gh pr create` once per repo and branch, and a worktree removal once per worktree, so the
# author triages the memory notes at risk.
#
# Every refusal is paired with the allowed form next to it, because a guard that has stopped firing
# passes every "allowed" case too. HOME, the plugin data folder and the session folder all sit in
# the test's own folder, so the guard never reads the real ~/.claude. The session folder is not a
# git repo, as /work is not, so the guard has to find the repo from the command.

load helpers/repo

SESSION=test-session

setup() {
  export HOME="$BATS_TEST_TMPDIR/home"
  export GIT_CONFIG_GLOBAL=/dev/null
  export GIT_CONFIG_NOSYSTEM=1
  export CLAUDE_PLUGIN_DATA="$BATS_TEST_TMPDIR/plugin-data"
  export CLAUDE_PROJECT_DIR="$BATS_TEST_TMPDIR/work"
  unset ATOMAUT_SKIP_MEMORY_TRIAGE
  WORK="$CLAUDE_PROJECT_DIR"
  REPO="$WORK/repo"
  MEMORY="$HOME/.claude/projects/$(folder_name "$WORK")/memory"
  mkdir -p "$HOME/.claude" "$WORK"
  make_repo "$REPO"
}

# folder_name <path> -- how Claude Code names a project folder: every non-alphanumeric becomes "-".
folder_name() { printf '%s' "$1" | sed 's/[^A-Za-z0-9]/-/g'; }

# make_repo <dir> -- a repo on branch feat/abc-148-x, made now. The branch start is the cut date.
make_repo() {
  mkdir -p "$1"
  git -C "$1" init -q -b main
  git -C "$1" config user.name t
  git -C "$1" config user.email t@t
  git -C "$1" commit -q --allow-empty -m base
  git -C "$1" checkout -q -b feat/abc-148-x
}

# note <folder> <name> [session] [body] -- a note written now, so it counts as changed on the
# branch. By default the session that the guard is told about saved it.
note() {
  mkdir -p "$1"
  printf -- '---\nname: %s\ndescription: d\nmetadata:\n  type: feedback\n  originSessionId: %s\n---\n%s\n' \
    "$2" "${3:-$SESSION}" "${4:-Body of $2.}" >"$1/$2.md"
}

# stranger <folder> <name> -- a note from another session that names nothing about this work.
stranger() { note "$1" "$2" other-session "Something unrelated."; }

# meta_note <folder> <name> <metadata line> -- a note with one more metadata line.
meta_note() {
  mkdir -p "$1"
  printf -- '---\nname: %s\ndescription: d\nmetadata:\n  type: feedback\n  %s\n---\nBody.\n' "$2" "$3" >"$1/$2.md"
}

# old_note <folder> <name> -- a note from before the branch: both its dates are in the year 2000.
old_note() {
  mkdir -p "$1"
  printf -- '---\nname: %s\ndescription: d\nmetadata:\n  type: feedback\n  originSessionId: %s\n  modified: 2000-01-01T00:00:00Z\n---\nBody of %s.\n' \
    "$2" "$SESSION" "$2" >"$1/$2.md"
  touch -t 200001010000 "$1/$2.md"
}

# make_worktree <path> -- a linked worktree of $REPO, the way `git worktree add` makes one.
make_worktree() { git -C "$REPO" worktree add -q "$1" -b "feat/wt-$(basename "$1")"; }

# wt_note <worktree> <name> -- a note in the worktree's own agent-memory-local store.
wt_note() { note "$1/.claude/agent-memory-local/some-agent" "$2"; }

# payload <tool> <tool_input JSON> <cwd> [extra JSON] -- a hook input.
payload() {
  local extra="${4:-}"
  [ -n "$extra" ] || extra='{}'
  jq -cn --arg tool "$1" --argjson input "$2" --arg cwd "$3" --arg session "$SESSION" --argjson extra "$extra" \
    '{tool_name: $tool, tool_input: $input, cwd: $cwd, session_id: $session} + $extra'
}

# guard <command> [cwd] [extra JSON merged into the payload] -- run the hook on a Bash call.
guard() {
  local input
  input=$(jq -cn --arg command "$1" '{command: $command}')
  run run_hook memory-triage-guard.mjs "$(payload Bash "$input" "${2:-$REPO}" "${3:-}")"
  [ "$status" -eq 0 ]
}

# exit_guard <cwd> <action> [extra JSON] -- run the hook on an ExitWorktree call.
exit_guard() {
  local input
  input=$(jq -cn --arg action "$2" '{action: $action}')
  run run_hook memory-triage-guard.mjs "$(payload ExitWorktree "$input" "$1" "${3:-}")"
  [ "$status" -eq 0 ]
}

refused() { has '"permissionDecision":"deny"'; }
allowed() { [ "$output" = '{"suppressOutput":true}' ]; }
markers() { find "$CLAUDE_PLUGIN_DATA/memory-triage" -type f 2>/dev/null | wc -l | tr -d ' '; }
reset_markers() { rm -rf "$CLAUDE_PLUGIN_DATA/memory-triage"; }

# -- gh pr create -------------------------------------------------------------------------------

@test "a PR with notes that look like the branch's work is refused once, naming the count, the cause and the skill" {
  note "$MEMORY" first
  note "$MEMORY" second
  guard 'gh pr create --draft --title "fix: x"'
  refused
  has '2 untriaged memory notes look like work on branch feat/abc-148-x'
  has 'this session saved them'
  has 'lists all 2 untriaged notes changed since'
  has 'atomaut-tools:tool-promote-memory'
  has "--project=$(folder_name "$WORK")"
  has "Keep the notes whose scope is exactly auto:$(folder_name "$WORK")"
  has 'run this same command again'
  [ "$(markers)" = 1 ]
}

@test "one note reads in the singular" {
  note "$MEMORY" first
  guard 'gh pr create'
  refused
  has '1 untriaged memory note looks like work on branch'
  has 'this session saved it, or it sits in'
}

@test "the same command again passes" {
  note "$MEMORY" first
  guard 'gh pr create'
  refused
  guard 'gh pr create'
  allowed
}

@test "a branch with only older notes passes, and leaves no marker" {
  old_note "$MEMORY" before-the-branch
  guard 'gh pr create'
  allowed
  [ "$(markers)" = 0 ]
}

# -- which notes count --------------------------------------------------------------------------

@test "notes from other sessions that name nothing about the work do not stop the PR" {
  stranger "$MEMORY" one
  stranger "$MEMORY" two
  guard 'gh pr create'
  allowed
  [ "$(markers)" = 0 ]
}

@test "a note from another session that names the branch's ticket counts" {
  stranger "$MEMORY" one
  note "$MEMORY" about-it other-session 'Found while doing ABC-148.'
  guard 'gh pr create'
  refused
  has '1 untriaged memory note looks like work'
  has 'lists all 2 untriaged notes'
}

@test "a note from another session that names the branch counts" {
  note "$MEMORY" about-it other-session 'Learned on feat/abc-148-x, the hard way.'
  guard 'gh pr create'
  refused
}

@test "a note in the repo's own agent memory counts, whoever saved it" {
  stranger "$REPO/.claude/agent-memory-local/some-agent" in-repo
  guard 'gh pr create'
  refused
}

@test "personal agent memory never counts" {
  old_note "$MEMORY" mine
  note "$HOME/.claude/agent-memory/some-agent" personal
  guard 'gh pr create'
  allowed
}

@test "notes from a sibling project folder do not count, though its name contains the session's" {
  old_note "$MEMORY" mine
  note "$HOME/.claude/projects/$(folder_name "$WORK")-other/memory" sibling
  guard 'gh pr create'
  allowed
}

@test "with no memory folder for the session, auto-memory notes do not count" {
  mkdir -p "$BATS_TEST_TMPDIR/elsewhere"
  export CLAUDE_PROJECT_DIR="$BATS_TEST_TMPDIR/elsewhere"
  note "$HOME/.claude/projects/-some-other-project/memory" stranger
  guard 'gh pr create'
  allowed
}

@test "with no memory folder for the session, a note in the repo's own memory still counts" {
  mkdir -p "$BATS_TEST_TMPDIR/elsewhere"
  export CLAUDE_PROJECT_DIR="$BATS_TEST_TMPDIR/elsewhere"
  stranger "$REPO/.claude/agent-memory-local/some-agent" in-repo
  guard 'gh pr create'
  refused
  has '--scope local'
  lacks '--project='
}

@test "a session in a subfolder of the repo uses the repo's memory folder" {
  mkdir -p "$REPO/packages/ui"
  export CLAUDE_PROJECT_DIR="$REPO/packages/ui"
  note "$HOME/.claude/projects/$(folder_name "$REPO")/memory" first
  guard 'gh pr create' "$REPO/packages/ui"
  refused
  has "--project=$(folder_name "$REPO")"
}

@test "a session in a worktree uses the main repo's memory folder" {
  make_worktree "$WORK/wt"
  export CLAUDE_PROJECT_DIR="$WORK/wt"
  # Claude Code names the folder from a resolved path, which git also reports for a worktree's main repo.
  local resolved
  resolved=$(cd "$REPO" && pwd -P)
  note "$HOME/.claude/projects/$(folder_name "$resolved")/memory" first
  guard 'gh pr create' "$WORK/wt"
  refused
  has "--project=$(folder_name "$resolved")"
}

# -- finding the command and the repo -----------------------------------------------------------

@test "from a session that is not in a repo, a cd in the command finds the repo" {
  note "$MEMORY" first
  guard 'cd repo && gh pr create' "$WORK"
  refused
  has "--repo $REPO"
}

@test "from a session that is not in a repo, a command with no cd passes" {
  note "$MEMORY" first
  guard 'gh pr create' "$WORK"
  allowed
  [ "$(markers)" = 0 ]
}

@test "a cd to a quoted path with a space is followed" {
  make_repo "$WORK/my repo"
  note "$MEMORY" first
  guard 'cd "my repo" && gh pr create' "$WORK"
  refused
  has "--repo $WORK/my repo"
}

@test "a cd the hook cannot resolve passes, even from inside a repo, because the guard never guesses" {
  note "$MEMORY" first
  guard 'cd "$SOMEWHERE" && gh pr create' "$REPO"
  allowed
  guard 'cd - && gh pr create' "$REPO"
  allowed
  guard 'cd repo $(whoami) && gh pr create' "$WORK"
  allowed
}

@test "a cd with a redirection, a pushd, a brace group and a subshell are all followed" {
  note "$MEMORY" first
  local command
  for command in \
    'cd repo 2>/dev/null && gh pr create' \
    'pushd repo >/dev/null && gh pr create' \
    '{ cd repo; gh pr create; }' \
    '(cd repo && gh pr create)'; do
    reset_markers
    guard "$command" "$WORK"
    refused
  done
}

@test "a cd inside a subshell does not carry to a later statement, or to the next subshell" {
  note "$MEMORY" first
  guard '(cd repo && ls) && gh pr create' "$WORK"
  allowed
  guard '(cd repo && ls) && (gh pr create)' "$WORK"
  allowed
}

@test "gh pr create after env, time, then and a repo flag is seen" {
  note "$MEMORY" first
  local command
  for command in \
    'env gh pr create' \
    'time gh pr create' \
    'if true; then gh pr create; fi' \
    'gh pr create -R example/plugin'; do
    reset_markers
    guard "$command"
    refused
  done
}

@test "text that only mentions gh pr create is not a PR, and does not spend the stop" {
  note "$MEMORY" first
  guard 'grep -rn "x; gh pr create" docs'
  allowed
  guard $'git commit -m "$(cat <<\'EOF\'\nfix: x\n\ngh pr create opens the PR\nEOF\n)"'
  allowed
  guard 'echo "now run gh pr create"'
  allowed
  guard 'gh pr create --help'
  allowed
  guard 'gh pr create -h'
  allowed
  [ "$(markers)" = 0 ]
  guard 'gh pr create'
  refused
}

@test "a heredoc body that mentions gh pr create is not a PR, and a heredoc on a real one is" {
  note "$MEMORY" first
  guard $'cat > notes.md <<\'EOF\'\ngh pr create is how we open PRs\nEOF'
  allowed
  [ "$(markers)" = 0 ]
  guard $'gh pr create --body-file - <<\'EOF\'\nthe body\nEOF'
  refused
}

@test "gh pr create inside a command substitution is seen" {
  note "$MEMORY" first
  guard 'url=$(gh pr create --fill)'
  refused
  reset_markers
  guard 'echo "$(gh pr create --fill)"'
  allowed
}

@test "gh pr ready and gh pr view are not stopped" {
  note "$MEMORY" first
  guard 'gh pr ready 12'
  allowed
  guard 'gh pr view 12 --web'
  allowed
  [ "$(markers)" = 0 ]
}

@test "other commands are not stopped" {
  note "$MEMORY" first
  guard 'git status'
  allowed
}

# -- skipping, failing and remembering ----------------------------------------------------------

@test "ATOMAUT_SKIP_MEMORY_TRIAGE=1 in the environment passes" {
  note "$MEMORY" first
  ATOMAUT_SKIP_MEMORY_TRIAGE=1 guard 'gh pr create'
  allowed
  [ "$(markers)" = 0 ]
}

@test "ATOMAUT_SKIP_MEMORY_TRIAGE=1 in front of the command passes" {
  note "$MEMORY" first
  guard 'ATOMAUT_SKIP_MEMORY_TRIAGE=1 gh pr create'
  allowed
  [ "$(markers)" = 0 ]
}

@test "ATOMAUT_SKIP_MEMORY_TRIAGE=1 inside a quoted argument does not skip" {
  note "$MEMORY" first
  guard 'gh pr create --body "set ATOMAUT_SKIP_MEMORY_TRIAGE=1 to skip"'
  refused
}

@test "a scan that fails passes, and leaves no marker" {
  note "$MEMORY" first
  mkdir -p "$BATS_TEST_TMPDIR/fakebin"
  printf '#!/bin/sh\nexit 1\n' >"$BATS_TEST_TMPDIR/fakebin/python3"
  chmod +x "$BATS_TEST_TMPDIR/fakebin/python3"
  export PATH="$BATS_TEST_TMPDIR/fakebin:$PATH"
  guard 'gh pr create'
  allowed
  [ "$(markers)" = 0 ]
}

@test "input that is not JSON allows the command, and tells the person" {
  run run_hook memory-triage-guard.mjs 'not json'
  [ "$status" -eq 0 ]
  has '"systemMessage"'
  lacks '"permissionDecision"'
}

@test "a marker that cannot be written passes, because a retry would be refused again" {
  note "$MEMORY" first
  : >"$BATS_TEST_TMPDIR/not-a-folder"
  export CLAUDE_PLUGIN_DATA="$BATS_TEST_TMPDIR/not-a-folder"
  guard 'gh pr create'
  allowed
}

@test "a repo with no commit passes without a word" {
  rm -rf "$REPO"
  mkdir -p "$REPO"
  git -C "$REPO" init -q -b main
  note "$MEMORY" first
  guard 'gh pr create'
  allowed
}

@test "a detached HEAD passes, because there is no branch to ask about" {
  note "$MEMORY" first
  git -C "$REPO" checkout -q --detach
  guard 'gh pr create'
  allowed
}

@test "the marker belongs to a branch, so the next branch is asked again" {
  note "$MEMORY" first
  guard 'gh pr create'
  refused
  git -C "$REPO" checkout -q -b feat/second
  note "$MEMORY" second
  guard 'gh pr create'
  refused
  has 'work on branch feat/second'
}

@test "a branch deleted and made again under the same name is asked again" {
  note "$MEMORY" first
  guard 'gh pr create'
  refused
  git -C "$REPO" checkout -q main
  git -C "$REPO" branch -q -D feat/abc-148-x
  GIT_COMMITTER_DATE='2020-01-01T00:00:00Z' git -C "$REPO" checkout -q -b feat/abc-148-x
  guard 'gh pr create'
  refused
}

# -- subagents ----------------------------------------------------------------------------------

@test "a subagent is told not to open the PR, not to retry it, and to report back to its caller" {
  note "$MEMORY" first
  guard 'gh pr create' "$REPO" '{"agent_id":"a1b2c3","agent_type":"general-purpose"}'
  refused
  has 'Do not open the PR yet, and do not retry it yourself'
  has 'return to your caller'
  lacks 'run this same command again'
  lacks 'is allowed'
}

@test "a subagent's retry passes once the caller has been told" {
  note "$MEMORY" first
  guard 'gh pr create' "$REPO" '{"agent_id":"a1b2c3"}'
  refused
  guard 'gh pr create' "$REPO" '{"agent_id":"a1b2c3"}'
  allowed
}

# -- worktree removal ---------------------------------------------------------------------------

@test "removing a worktree that holds notes is refused once, naming the count and the path" {
  make_worktree "$WORK/wt"
  wt_note "$WORK/wt" first
  wt_note "$WORK/wt" second
  guard "git worktree remove $WORK/wt"
  refused
  has '2 memory notes in the worktree'
  has 'are not promoted'
  has 'deletes them'
  has "$WORK/wt"
  has 'atomaut-tools:tool-promote-memory'
  has '--include-marked --include-user'
  [ "$(markers)" = 1 ]
}

@test "the same removal again passes" {
  make_worktree "$WORK/wt"
  wt_note "$WORK/wt" first
  guard "git worktree remove $WORK/wt"
  refused
  guard "git worktree remove $WORK/wt"
  allowed
}

@test "a worktree with no notes is removed without a word" {
  make_worktree "$WORK/wt"
  guard "git worktree remove $WORK/wt"
  allowed
  [ "$(markers)" = 0 ]
}

@test "a note kept private, or about the user, still goes with the worktree, so it counts" {
  make_worktree "$WORK/wt"
  meta_note "$WORK/wt/.claude/agent-memory-local/some-agent" kept 'triaged: 2026-10-19'
  meta_note "$WORK/wt/.claude/agent-memory-local/some-agent" about-me 'type: user'
  guard "git worktree remove $WORK/wt"
  refused
  has '2 memory notes in the worktree'
}

@test "a promoted note does not count, because its copy lives elsewhere" {
  make_worktree "$WORK/wt"
  meta_note "$WORK/wt/.claude/agent-memory-local/some-agent" shipped 'promoted: 2026-10-19 rule atomaut'
  guard "git worktree remove $WORK/wt"
  allowed
}

@test "notes in the main checkout do not count against a worktree that has none" {
  make_worktree "$WORK/wt"
  note "$REPO/.claude/agent-memory-local/some-agent" in-main
  guard "git worktree remove $WORK/wt"
  allowed
}

@test "--force and -C and a relative path are all followed" {
  make_worktree "$WORK/wt"
  wt_note "$WORK/wt" first
  guard "git -C $REPO worktree remove --force ../wt" "$WORK"
  refused
  has "the worktree $WORK/wt "
}

@test "a cd earlier in the command moves a relative path" {
  make_worktree "$WORK/wt"
  wt_note "$WORK/wt" first
  guard 'cd repo && git worktree remove ../wt' "$WORK"
  refused
}

@test "git worktree list and add are not stopped" {
  make_worktree "$WORK/wt"
  wt_note "$WORK/wt" first
  guard 'git worktree list'
  allowed
  guard "git worktree add $WORK/other -b other"
  allowed
}

@test "a path inside the main checkout is not a worktree, so it passes" {
  wt_note "$REPO" first
  guard "git worktree remove $REPO"
  allowed
}

@test "a worktree removal whose scan fails passes, and leaves no marker" {
  make_worktree "$WORK/wt"
  wt_note "$WORK/wt" first
  mkdir -p "$BATS_TEST_TMPDIR/fakebin"
  printf '#!/bin/sh\nexit 1\n' >"$BATS_TEST_TMPDIR/fakebin/python3"
  chmod +x "$BATS_TEST_TMPDIR/fakebin/python3"
  export PATH="$BATS_TEST_TMPDIR/fakebin:$PATH"
  guard "git worktree remove $WORK/wt"
  allowed
  [ "$(markers)" = 0 ]
}

@test "a new worktree at the path of a removed one is asked again" {
  make_worktree "$WORK/wt"
  wt_note "$WORK/wt" first
  guard "git worktree remove $WORK/wt"
  refused
  git -C "$REPO" worktree remove --force "$WORK/wt"
  git -C "$REPO" worktree add -q "$WORK/wt" -b feat/wt-again
  wt_note "$WORK/wt" second
  guard "git worktree remove $WORK/wt"
  refused
}

@test "a subagent is told not to remove the worktree, and to report back to its caller" {
  make_worktree "$WORK/wt"
  wt_note "$WORK/wt" first
  guard "git worktree remove $WORK/wt" "$REPO" '{"agent_id":"a1b2c3"}'
  refused
  has 'Do not remove the worktree yet, and do not retry it yourself'
  has 'return to your caller'
}

@test "ATOMAUT_SKIP_MEMORY_TRIAGE=1 lets a worktree be removed" {
  make_worktree "$WORK/wt"
  wt_note "$WORK/wt" first
  ATOMAUT_SKIP_MEMORY_TRIAGE=1 guard "git worktree remove $WORK/wt"
  allowed
  guard "ATOMAUT_SKIP_MEMORY_TRIAGE=1 git worktree remove $WORK/wt"
  allowed
}

@test "ExitWorktree with remove, from a worktree that holds notes, is refused once" {
  make_worktree "$WORK/wt"
  wt_note "$WORK/wt" first
  exit_guard "$WORK/wt" remove
  refused
  has '1 memory note in the worktree'
  has 'call ExitWorktree with the same arguments'
  exit_guard "$WORK/wt" remove
  allowed
}

@test "ExitWorktree with remove, from a subfolder of the worktree, finds the worktree" {
  make_worktree "$WORK/wt"
  mkdir -p "$WORK/wt/packages/ui"
  wt_note "$WORK/wt" first
  exit_guard "$WORK/wt/packages/ui" remove
  refused
  has "the worktree $WORK/wt "
}

@test "ExitWorktree with keep, or from the main checkout, is not stopped" {
  make_worktree "$WORK/wt"
  wt_note "$WORK/wt" first
  exit_guard "$WORK/wt" keep
  allowed
  wt_note "$REPO" in-main
  exit_guard "$REPO" remove
  allowed
  [ "$(markers)" = 0 ]
}

@test "with no data folder given, it remembers in atomaut-tools' own, not in atomaut's" {
  unset CLAUDE_PLUGIN_DATA
  note "$MEMORY" first
  guard 'gh pr create --title "fix: x"'
  refused
  [ -d "$HOME/.claude/plugins/data/atomaut-tools-hey-proxie/memory-triage" ]
}
