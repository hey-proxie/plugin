#!/usr/bin/env bats
# Tests for scan_notes.py, the read-only scanner behind the tool-promote-memory skill.
#
# The skill's PR-time use depends on three filters: skip a note a person already
# decided about (`promoted:` or `triaged:`), keep only notes changed since a date,
# and work out that date from the branch. A filter that drops everything looks
# exactly like "nothing to triage", so every case below pairs a note that must
# stay with a note that must go, and the date tests put notes on both sides of a
# tight cutoff so a wrong cutoff (too late, from the wrong entry, from the wrong
# date kind) changes the answer.
#
# HOME points at an empty folder so the scanner never reads the real ~/.claude,
# and git ignores the global and system config so a hostile one cannot break a case.

SCAN="$(cd "$(dirname "${BATS_TEST_FILENAME}")/../skills/tool-promote-memory/scripts" && pwd)/scan_notes.py"

load helpers/git-env

setup() {
  export HOME="$BATS_TEST_TMPDIR/home"
  export GIT_CONFIG_GLOBAL=/dev/null
  export GIT_CONFIG_NOSYSTEM=1
  NOTES="$BATS_TEST_TMPDIR/notes"
  REPO="$BATS_TEST_TMPDIR/repo"
  mkdir -p "$HOME/.claude" "$NOTES" "$REPO"
  git -C "$REPO" init -q -b main
  git -C "$REPO" config user.name t
  git -C "$REPO" config user.email t@t
  cd "$BATS_TEST_TMPDIR"
}

# note <name> [metadata line ...] -- a note with Claude Code's own metadata block.
# Its file time is year 2000 unless NOTE_MTIME (touch -t format) says otherwise, so the
# `modified:` line is what the date tests exercise.
note() {
  local name="$1"
  shift
  note_in "$NOTES" "$name" "$@"
}

# note_in <folder> <name> [metadata line ...]
note_in() {
  local dir="$1" name="$2"
  shift 2
  mkdir -p "$dir"
  {
    printf -- '---\nname: %s\ndescription: d\nmetadata:\n  type: feedback\n  originSessionId: sess-%s\n' "$name" "$name"
    local line
    for line in "$@"; do printf '  %s\n' "$line"; done
    printf -- '---\nBody of %s.\n' "$name"
  } >"$dir/$name.md"
  touch -t "${NOTE_MTIME:-200001010000}" "$dir/$name.md"
}

# scan [args ...] -- run the scanner on $NOTES; leaves the JSON in $output.
scan() {
  run python3 -I "$SCAN" --repo "$REPO" --dir "$NOTES" --scope auto "$@"
}

# py <python expression over d> -- evaluate against the JSON in $output.
py() {
  python3 -c "import json,sys; d=json.load(sys.stdin); print($1)" <<<"$output"
}

# names -- the kept note names, sorted, space separated.
names() { py "' '.join(sorted(n['name'] for n in d['notes']))"; }

# field <key> -- a top-level key of the JSON output.
field() { py "d['$1']"; }

# commit_at <author date> <committer date> <message> -- an empty commit with both dates pinned.
commit_at() {
  GIT_AUTHOR_DATE="$1" GIT_COMMITTER_DATE="$2" git -C "$REPO" commit -q --allow-empty -m "$3"
}

# init_main -- a base commit on main, with origin/main and origin/HEAD pointing at it.
init_main() {
  git -C "$REPO" commit -q --allow-empty -m base
  git -C "$REPO" update-ref refs/remotes/origin/main HEAD
  git -C "$REPO" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main
}

# -- what a note reports ------------------------------------------------------

@test "reads modified and session from the metadata block" {
  note one "modified: 2026-10-13T13:21:49.097Z"
  scan
  [ "$status" -eq 0 ]
  [ "$(names)" = "one" ]
  [ "$(py "(d['notes'][0]['modified_source'], d['notes'][0]['session'])")" = "('frontmatter', 'sess-one')" ]
}

@test "the later of modified: and the file time counts, and the output says which" {
  NOTE_MTIME=202601010000 note edited "modified: 2020-01-01T00:00:00Z"
  note stamped "modified: 2099-01-01T00:00:00Z"
  scan --since 2025-06-01
  [ "$status" -eq 0 ]
  [ "$(names)" = "edited stamped" ]
  [ "$(py "sorted((n['name'], n['modified_source']) for n in d['notes'])")" = "[('edited', 'file time'), ('stamped', 'frontmatter')]" ]
}

@test "an escaped quote in a description loses its backslash" {
  note one
  sed -i.bak 's/^description: d$/description: "say \\"hi\\""/' "$NOTES/one.md" && rm "$NOTES/one.md.bak"
  scan
  [ "$(py "d['notes'][0]['description']")" = 'say "hi"' ]
}

@test "tickets: any team key counts, and UTF-8 or SHA-256 do not" {
  note one
  printf 'See OBS-2593, ENG-3087, WEB-1833 and AI-1773. Not UTF-8, not SHA-256.\n' >>"$NOTES/one.md"
  scan
  [ "$(py "d['notes'][0]['tickets']")" = "['AI-1773', 'ENG-3087', 'OBS-2593', 'WEB-1833']" ]
}

@test "same_name_elsewhere lists a match once, and sees a differently prefixed name" {
  note x
  mkdir -p "$HOME/.claude/projects/p1/memory"
  note_in "$HOME/.claude/projects/p1/memory" feedback-x
  scan
  [ "$status" -eq 0 ]
  [ "$(py "[p.rsplit('/', 1)[-1] for n in d['notes'] if n['name'] == 'x' for p in n['same_name_elsewhere']]")" = "['feedback-x.md']" ]
}

@test "type: user notes are skipped unless asked for" {
  note mine "modified: 2026-10-13T00:00:00Z"
  sed -i.bak 's/type: feedback/type: user/' "$NOTES/mine.md" && rm "$NOTES/mine.md.bak"
  scan
  [ "$(names)" = "" ]
  scan --include-user
  [ "$(names)" = "mine" ]
}

@test "a relative --dir still gives absolute paths" {
  note one
  run python3 -I "$SCAN" --repo "$REPO" --dir notes --scope auto
  [ "$status" -eq 0 ]
  [ "$(py "d['notes'][0]['path'].startswith('/')")" = "True" ]
}

@test "a dotfile name has no extension, and a name with a trailing dot does (same on every Python)" {
  note one
  printf 'Look at `src/.hidden` and `src/gone...` and `src/gone.ts`.\n' >>"$NOTES/one.md"
  git -C "$REPO" commit -q --allow-empty -m base
  scan
  [ "$status" -eq 0 ]
  [ "$(py "sorted(d['notes'][0]['paths_missing'])")" = "['src/gone...', 'src/gone.ts']" ]
}

@test "the output has exactly the documented keys" {
  note one
  scan
  [ "$(py "sorted(d)")" = "['checked_against', 'count', 'notes', 'repo', 'repos_failed', 'since', 'since_source', 'skipped_before_since', 'skipped_marked']" ]
  [ "$(py "sorted(d['notes'][0])")" = "['age_days', 'bytes', 'description', 'folder', 'modified', 'modified_source', 'name', 'path', 'paths_missing', 'paths_moved', 'promoted', 'same_name_elsewhere', 'scope', 'session', 'tickets', 'triaged', 'type', 'wikilinks', 'wikilinks_unresolved']" ]
}

@test "--limit is gone" {
  note one
  scan --limit 1
  [ "$status" -eq 2 ]
}

# -- marked notes -------------------------------------------------------------

@test "skips notes marked promoted or triaged, and counts them" {
  note keep "modified: 2026-10-13T00:00:00Z"
  note done "modified: 2026-10-13T00:00:00Z" "promoted: 2026-10-13 repo-rule x"
  note seen "modified: 2026-10-13T00:00:00Z" "triaged: 2026-10-13"
  scan
  [ "$status" -eq 0 ]
  [ "$(names)" = "keep" ]
  [ "$(field skipped_marked)" = "2" ]
}

@test "--include-marked keeps marked notes" {
  note keep "modified: 2026-10-13T00:00:00Z"
  note done "modified: 2026-10-13T00:00:00Z" "promoted: 2026-10-13 repo-rule x"
  scan --include-marked
  [ "$status" -eq 0 ]
  [ "$(names)" = "done keep" ]
}

# -- --since ------------------------------------------------------------------

@test "--since keeps newer notes and drops older ones" {
  note old "modified: 2026-09-01T00:00:00Z"
  note new "modified: 2026-10-13T00:00:00Z"
  scan --since 2026-10-01
  [ "$status" -eq 0 ]
  [ "$(names)" = "new" ]
  [ "$(field skipped_before_since)" = "1" ]
}

@test "--since is inclusive of the day itself" {
  note same "modified: 2026-10-01T00:00:00Z"
  scan --since 2026-10-01
  [ "$(names)" = "same" ]
}

@test "a note with no modified: falls back to its file time" {
  note old
  NOTE_MTIME=202601010000 note new
  scan --since 2020-01-01
  [ "$status" -eq 0 ]
  [ "$(names)" = "new" ]
  [ "$(py "d['notes'][0]['modified_source']")" = "file time" ]
}

@test "a bad --since date exits with a message" {
  note one "modified: 2026-10-13T00:00:00Z"
  scan --since nope
  [ "$status" -eq 1 ]
  grep -q "YYYY-MM-DD" <<<"$output"
}

# -- --since-branch -----------------------------------------------------------

@test "--since-branch uses the date the branch was created" {
  init_main
  GIT_COMMITTER_DATE="2020-01-01T00:00:00+00:00" git -C "$REPO" checkout -q -b feat/x
  note before "modified: 2019-12-31T00:00:00Z"
  note after "modified: 2020-01-02T00:00:00Z"
  scan --since-branch
  [ "$status" -eq 0 ]
  [ "$(names)" = "after" ]
  [ "$(field since_source)" = "branch created (reflog)" ]
  [ "$(field since | cut -c1-19)" = "2020-01-01T00:00:00" ]
}

@test "--since-branch takes the oldest reflog entry, not the newest" {
  init_main
  GIT_COMMITTER_DATE="2020-01-01T00:00:00+00:00" git -C "$REPO" checkout -q -b feat/x
  commit_at "2020-09-01T00:00:00+00:00" "2020-09-01T00:00:00+00:00" later
  note early "modified: 2020-05-01T00:00:00Z"
  note too_early "modified: 2019-12-31T00:00:00Z"
  scan --since-branch
  [ "$status" -eq 0 ]
  [ "$(names)" = "early" ]
}

@test "--since-branch with no reflog uses the oldest author date, not commit order or committer date" {
  init_main
  git -C "$REPO" -c core.logAllRefUpdates=false checkout -q -b feat/y
  commit_at "2020-06-01T12:00:00+00:00" "2021-01-01T00:00:00+00:00" first
  commit_at "2020-09-01T12:00:00+00:00" "2021-02-01T00:00:00+00:00" second
  note before "modified: 2020-05-01T00:00:00Z"
  note after "modified: 2020-07-01T00:00:00Z"
  scan --since-branch
  [ "$status" -eq 0 ]
  [ "$(names)" = "after" ]
  [ "$(field since_source)" = "oldest author date on the branch" ]
  [ "$(field since | cut -c1-19)" = "2020-06-01T12:00:00" ]
}

@test "--since-branch ignores the checkout time of a branch taken from its own remote" {
  local seed="$BATS_TEST_TMPDIR/seed" bare="$BATS_TEST_TMPDIR/remote.git"
  git init -q --bare -b main "$bare"
  git init -q -b main "$seed"
  git -C "$seed" config user.name t
  git -C "$seed" config user.email t@t
  git -C "$seed" commit -q --allow-empty -m base
  git -C "$seed" remote add origin "$bare"
  git -C "$seed" push -q origin main
  git -C "$seed" checkout -q -b feat/old
  GIT_AUTHOR_DATE="2020-06-01T00:00:00+00:00" GIT_COMMITTER_DATE="2020-06-01T00:00:00+00:00" git -C "$seed" commit -q --allow-empty -m work
  git -C "$seed" push -q origin feat/old
  git clone -q "$bare" "$BATS_TEST_TMPDIR/clone"
  git -C "$BATS_TEST_TMPDIR/clone" checkout -q feat/old
  note before "modified: 2020-05-01T00:00:00Z"
  note after "modified: 2020-07-01T00:00:00Z"
  run python3 -I "$SCAN" --repo "$BATS_TEST_TMPDIR/clone" --dir "$NOTES" --scope auto --since-branch
  [ "$status" -eq 0 ]
  [ "$(names)" = "after" ]
  [ "$(field since_source)" = "oldest author date on the branch" ]
}

@test "--since-branch will not use the checkout time of a remote branch that has no commits of its own" {
  local seed="$BATS_TEST_TMPDIR/seed" bare="$BATS_TEST_TMPDIR/remote.git"
  git init -q --bare -b main "$bare"
  git init -q -b main "$seed"
  git -C "$seed" config user.name t
  git -C "$seed" config user.email t@t
  git -C "$seed" commit -q --allow-empty -m base
  git -C "$seed" remote add origin "$bare"
  git -C "$seed" push -q origin main
  git -C "$seed" push -q origin main:feat/empty
  git clone -q "$bare" "$BATS_TEST_TMPDIR/clone"
  git -C "$BATS_TEST_TMPDIR/clone" checkout -q feat/empty
  note one "modified: 2020-07-01T00:00:00Z"
  run python3 -I "$SCAN" --repo "$BATS_TEST_TMPDIR/clone" --dir "$NOTES" --scope auto --since-branch
  [ "$status" -eq 1 ]
  grep -q "Pass --since DATE" <<<"$output"
}

@test "--since-branch uses the reflog when origin/HEAD is not set" {
  git -C "$REPO" commit -q --allow-empty -m base
  GIT_COMMITTER_DATE="2020-01-01T00:00:00+00:00" git -C "$REPO" checkout -q -b feat/q
  note after "modified: 2020-01-02T00:00:00Z"
  scan --since-branch
  [ "$status" -eq 0 ]
  [ "$(field since_source)" = "branch created (reflog)" ]
}

@test "--since-branch with no reflog date and no origin/HEAD names the fix" {
  git -C "$REPO" commit -q --allow-empty -m base
  git -C "$REPO" -c core.logAllRefUpdates=false checkout -q -b feat/z
  note one "modified: 2026-10-13T00:00:00Z"
  scan --since-branch
  [ "$status" -eq 1 ]
  grep -q "origin/HEAD is not set" <<<"$output"
}

@test "--since-branch with nothing past the base exits and says to pass --since" {
  init_main
  note one "modified: 2026-10-13T00:00:00Z"
  scan --since-branch
  [ "$status" -eq 1 ]
  grep -q "Pass --since DATE" <<<"$output"
}

# -- repos and stores ---------------------------------------------------------

@test "a --repo that git cannot read exits with a message, not a clean run" {
  note one
  run python3 -I "$SCAN" --repo "$BATS_TEST_TMPDIR/nope" --dir "$NOTES" --scope auto
  [ "$status" -eq 1 ]
  grep -q "not a git repo" <<<"$output"
}

@test "--repos-root skips linked worktrees and reports a child git cannot read" {
  local root="$BATS_TEST_TMPDIR/root"
  git -C "$REPO" commit -q --allow-empty -m base
  mkdir -p "$root/broken/.git"
  git init -q "$root/real"
  git -C "$REPO" worktree add -q "$root/linked" -b other
  note one
  run python3 -I "$SCAN" --repo "$REPO" --repos-root "$root" --dir "$NOTES" --scope auto
  [ "$status" -eq 0 ]
  [ "$(py "sorted(p.rsplit('/', 1)[-1] for p in d['checked_against'])")" = "['real', 'repo']" ]
  [ "$(py "[p.rsplit('/', 1)[-1] for p in d['repos_failed']]")" = "['broken']" ]
}

@test "--project keeps only the matching auto-memory folders" {
  note_in "$HOME/.claude/projects/-Users-me-work/memory" in-work "modified: 2026-10-13T00:00:00Z"
  note_in "$HOME/.claude/projects/-Users-me-other/memory" in-other "modified: 2026-10-13T00:00:00Z"
  run python3 -I "$SCAN" --repo "$REPO" --scope auto --project me-work
  [ "$status" -eq 0 ]
  [ "$(names)" = "in-work" ]
}

@test "--project accepts a folder name that starts with a dash, as real ones do" {
  note_in "$HOME/.claude/projects/-Users-me-work/memory" in-work "modified: 2026-10-13T00:00:00Z"
  note_in "$HOME/.claude/projects/-Users-me-other/memory" in-other "modified: 2026-10-13T00:00:00Z"
  run python3 -I "$SCAN" --repo "$REPO" --scope auto --project -Users-me-work
  [ "$status" -eq 0 ]
  [ "$(names)" = "in-work" ]
}

@test "--project does not swallow the flag that follows it" {
  note_in "$HOME/.claude/projects/-Users-me-work/memory" in-work
  run python3 -I "$SCAN" --repo "$REPO" --scope auto --project --since 2026-01-01
  [ "$status" -eq 2 ]
  grep -q "argument --project: expected one argument" <<<"$output"
}

@test "--project at the end of the arguments is an argparse error, not a crash" {
  run python3 -I "$SCAN" --repo "$REPO" --scope auto --project
  [ "$status" -eq 2 ]
  grep -q "argument --project: expected one argument" <<<"$output"
}

@test "--project matches any folder whose name contains the text" {
  note_in "$HOME/.claude/projects/-Users-me-work/memory" in-work "modified: 2026-10-13T00:00:00Z"
  note_in "$HOME/.claude/projects/-Users-me-work-some-repo/memory" in-nested "modified: 2026-10-13T00:00:00Z"
  note_in "$HOME/.claude/projects/-Users-me-other/memory" in-other "modified: 2026-10-13T00:00:00Z"
  run python3 -I "$SCAN" --repo "$REPO" --scope auto --project=-Users-me-work
  [ "$status" -eq 0 ]
  [ "$(names)" = "in-nested in-work" ]
}

@test "--project with no match exits with a message" {
  note_in "$HOME/.claude/projects/-Users-me-work/memory" in-work
  run python3 -I "$SCAN" --repo "$REPO" --scope auto --project nothing-like-this
  [ "$status" -eq 1 ]
  grep -q "no auto-memory folder" <<<"$output"
}

@test "local scope also reads the store of the folder the session started in" {
  local launch="$BATS_TEST_TMPDIR/launch"
  note_in "$launch/.claude/agent-memory-local/some-agent" from-launch "modified: 2026-10-13T00:00:00Z"
  note_in "$REPO/.claude/agent-memory-local/some-agent" from-repo "modified: 2026-10-13T00:00:00Z"
  cd "$launch"
  run python3 -I "$SCAN" --repo "$REPO" --scope local
  [ "$status" -eq 0 ]
  [ "$(names)" = "from-launch from-repo" ]
}
