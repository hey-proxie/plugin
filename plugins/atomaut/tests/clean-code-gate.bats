#!/usr/bin/env bats
# Behavior tests for clean-code-gate.mjs -- the Stop gate's Clean Code half.
#
# Encodes the second expectation table in hooks/README.md. The gate has two
# independent halves and they fail differently:
#
#   Gate 1, lying comments: blocks outright, no disposition offered. A comment
#   naming a symbol this change removed, or a path that does not resolve, is
#   wrong rather than debatable.
#
#   Gate 2, candidates: blocks until every candidate carries a disposition
#   citing a real Clean Code principle and, for keeping/n-a, a reason of at
#   least four words. It checks SHAPE only -- never whether the call was right,
#   which is the part a hook cannot do.
#
# Dispositions are matched to candidates by line number, so every test derives
# the line from append_source rather than hardcoding it. A function candidate can
# also be matched by its function's name, when that name picks out one candidate.

load helpers/repo

setup() {
  REPO="$BATS_TEST_TMPDIR/repo"
  new_ts_repo "$REPO"
}

# gate <evidence> [stop_hook_active]
gate() {
  local evidence="$1" active="${2:-false}"
  local tp
  tp="$(transcript "$REPO" "$(tool_use Edit "$REPO/src/thing/service.ts")
$(tool_use Edit "$REPO/src/widget/index.ts")")"
  local payload
  payload=$(
    STOP_ACTIVE="$active" TP="$tp" REPO="$REPO" EVIDENCE="$evidence" python3 -c '
import json, os
print(json.dumps({
    "stop_hook_active": os.environ["STOP_ACTIVE"] == "true",
    "transcript_path": os.environ["TP"],
    "cwd": os.environ["REPO"],
    "last_assistant_message": os.environ["EVIDENCE"],
}))'
  )
  run run_hook clean-code-gate.mjs "$payload"
  [ "$status" -eq 0 ]
}

blocked() { [[ "$output" == *'"decision":"block"'* ]]; }
allowed() { [ "$output" = '{"suppressOutput":true}' ]; }

# report <file> <line> <principle> <verdict> <reason>
report() {
  printf 'CLEAN CODE\n%s:%s %s - %s: %s\n' "$1" "$2" "$3" "$4" "$5"
}

# --- the README table ------------------------------------------------------

@test "a clean tree is allowed" {
  gate 'done'
  allowed
}

@test "a doc comment added is allowed: noise here gets the gate bypassed" {
  append_source "$REPO" src/thing/service.ts '/** Sums the values. */' >/dev/null
  gate 'done'
  allowed
}

@test "a TODO blocks, and one reasoned disposition clears it" {
  local line
  line=$(append_source "$REPO" src/thing/service.ts '// TODO: revisit once the API settles')
  gate 'done'
  blocked
  [[ "$output" == *"todo comment"* ]]

  gate "$(report src/thing/service.ts "$line" 'todo comment' keeping 'tracked in the backlog as ENG-1234')"
  allowed
}

@test "a boolean flag argument blocks" {
  local line
  line=$(append_source "$REPO" src/thing/service.ts 'export function render(compact: boolean) {}')
  gate 'done'
  blocked
  gate "$(report src/thing/service.ts "$line" 'flag argument' fixed '')"
  allowed
}

@test "commented-out code blocks" {
  local line
  line=$(append_source "$REPO" src/thing/service.ts '// const previous = compute(input)')
  gate 'done'
  blocked
  gate "$(report src/thing/service.ts "$line" 'commented-out code' fixed '')"
  allowed
}

@test "a vague name blocks" {
  local line
  line=$(append_source "$REPO" src/thing/service.ts 'const data = load()')
  gate 'done'
  blocked
  [[ "$output" == *"names a category, not a thing"* ]]
  gate "$(report src/thing/service.ts "$line" 'meaningful names' fixed '')"
  allowed
}

@test "four arguments blocks" {
  append_source "$REPO" src/thing/service.ts \
    'export function build(a: string, b: string, c: string, d: string) {' >/dev/null
  local line
  line=$(append_source "$REPO" src/thing/service.ts '}')
  gate 'done'
  blocked
  [[ "$output" == *"argument"* ]]
}

@test "a bare reason blocks: a reasoned rejection passes, a bare one does not" {
  local line
  line=$(append_source "$REPO" src/thing/service.ts '// TODO: revisit once the API settles')
  gate "$(report src/thing/service.ts "$line" 'todo comment' keeping 'no')"
  blocked
  [[ "$output" == *"without a reason"* ]]
}

@test "every principle a detector emits is one the verifier accepts" {
  # The two halves of the gate share no list, so a detector could name a
  # principle verification rejects — and then the candidate is undisposable:
  # the template tells you to cite the very string that gets refused.
  run node -e '
    import("./plugins/atomaut/hooks/clean-code.mjs").then((m) => {
      const cited = new Set()
      const src = require("node:fs").readFileSync("plugins/atomaut/hooks/clean-code.mjs", "utf8")
      for (const [, name] of src.matchAll(/principle: \x27([a-z][a-z .-]+)\x27/g)) cited.add(name)
      const orphans = [...cited].filter((name) => !m.PRINCIPLES.includes(name))
      if (orphans.length) { console.log("ORPHANS " + orphans.join(", ")); process.exit(1) }
      console.log("ok")
    })
  '
  [ "$status" -eq 0 ]
}

@test "a comment candidate is disposable with the principle it is given" {
  local line
  line=$(append_source "$REPO" src/thing/service.ts '// TODO: revisit once the API settles')
  gate "$(report src/thing/service.ts "$line" 'bad comment' keeping 'records an upstream filter defect no name can carry')"
  allowed
}

@test "a corrected disposition supersedes the one it corrects" {
  # Reading this gate's feedback and re-citing is the behaviour it asks for.
  # Matching the earliest disposition made that impossible inside a session:
  # the first, wrong citation stayed authoritative however often it was fixed.
  local line
  line=$(append_source "$REPO" src/thing/service.ts '// TODO: revisit once the API settles')
  local wrong right
  wrong=$(report src/thing/service.ts "$line" 'tidy code rule' keeping 'tracked in the backlog as ENG-1234')
  right=$(report src/thing/service.ts "$line" 'todo comment' keeping 'tracked in the backlog as ENG-1234')

  gate "$wrong"
  blocked

  gate "$(printf '%s\n%s' "$wrong" "$right")"
  allowed
}

@test "a header that restates its declaration blocks" {
  local line
  line=$(append_source "$REPO" src/thing/service.ts '/** The user name. */')
  append_source "$REPO" src/thing/service.ts 'export const userName = load()' >/dev/null
  gate 'done'
  blocked
  [[ "$output" == *"mandated comment"* ]]

  gate "$(report src/thing/service.ts "$line" 'mandated comment' fixed '')"
  allowed
}

@test "a header that says something the signature cannot is left alone" {
  append_source "$REPO" src/thing/service.ts '/** Throws when the token has already been redeemed. */' >/dev/null
  append_source "$REPO" src/thing/service.ts 'export const userName = load()' >/dev/null
  gate 'done'
  allowed
}

@test "comment volume alone is not a finding" {
  # A ratio counts comments rather than reading them, and nothing in the book
  # proposes one. A file that is mostly prose but says something real each time
  # has no finding to answer.
  for n in 1 2 3 4 5 6 7 8 9 10 11 12; do
    append_source "$REPO" src/thing/service.ts "// Retried because the upstream returns 503 under load, run $n" >/dev/null
  done
  gate 'done'
  allowed
}

@test "a command with a typed parameter is not a CQS hybrid" {
  # The colon in `(key: string)` is a parameter annotation, not a return type.
  # Matching any colon on the line made every typed command a hybrid.
  append_source "$REPO" src/thing/service.ts 'const deleteLink = async (key: string) => { await go(key) }' >/dev/null
  gate 'done'
  allowed
}

@test "a command declared void or Promise<void> is not a CQS hybrid" {
  append_source "$REPO" src/thing/service.ts 'const removeLink = (key: string): Promise<void> => go(key)' >/dev/null
  gate 'done'
  allowed
}

@test "a command that returns a value is a CQS candidate" {
  local line
  line=$(append_source "$REPO" src/thing/service.ts 'const deleteLink = (key: string): boolean => go(key)')
  gate 'done'
  blocked
  [[ "$output" == *"command query separation"* ]]

  gate "$(report src/thing/service.ts "$line" 'command query separation' keeping 'deliberate, the caller needs to know whether anything was there')"
  allowed
}

@test "an invented principle blocks: not in the book's vocabulary" {
  local line
  line=$(append_source "$REPO" src/thing/service.ts '// TODO: revisit once the API settles')
  gate "$(report src/thing/service.ts "$line" 'tidy code rule' keeping 'tracked in the backlog as ENG-1234')"
  blocked
  [[ "$output" == *"not a Clean Code principle"* ]]
}

@test "fixed needs no reason, keeping and n/a do" {
  local line
  line=$(append_source "$REPO" src/thing/service.ts '// TODO: revisit once the API settles')
  gate "$(report src/thing/service.ts "$line" 'todo comment' fixed '')"
  allowed
  gate "$(report src/thing/service.ts "$line" 'todo comment' n/a 'generated file, not authored here')"
  allowed
}

@test "a candidate with no disposition at all blocks" {
  append_source "$REPO" src/thing/service.ts '// TODO: revisit once the API settles' >/dev/null
  gate 'CLEAN CODE'
  blocked
  [[ "$output" == *"has no disposition"* ]]
}

# --- gate 1: lying comments (blocks on its own) ----------------------------

@test "a comment naming a symbol this change removed blocks on its own" {
  # The comment has to be ADDED by this change and the symbol has to appear in
  # the diff's removed text. So: commit the symbol with no comment, then in one
  # change add a comment naming it and delete it.
  cat >"$REPO/src/thing/service.ts" <<'TS'
export function total(values: number[]) {
  return computeSubtotal(values)
}
const computeSubtotal = (v: number[]) => v.length
TS
  git -C "$REPO" commit --quiet -am 'add the helper'
  cat >"$REPO/src/thing/service.ts" <<'TS'
// Delegates to `computeSubtotal` for the per-line maths.
export function total(values: number[]) {
  return values.length
}
TS
  gate 'done'
  blocked
  [[ "$output" == *"computeSubtotal"* ]]
}

@test "a comment naming a path that does not resolve blocks" {
  append_source "$REPO" src/thing/service.ts '// See `src/thing/nowhere.ts` for the rest.' >/dev/null
  gate 'done'
  blocked
  [[ "$output" == *"does not resolve"* ]]
}

@test "a comment naming a path that DOES resolve is allowed" {
  append_source "$REPO" src/thing/service.ts '// See `src/widget/index.ts` for the rest.' >/dev/null
  gate 'done'
  allowed
}

# --- untested exports ------------------------------------------------------

@test "a new exported function in an index with no colocated test blocks" {
  append_source "$REPO" src/widget/index.ts 'export function assemble() { return 1 }' >/dev/null
  gate 'done'
  blocked
  # Naming one of the four reasons alongside the export clears it.
  gate 'assemble is a humble object wrapper, so a test would only restate the dependency chain'
  allowed
}

# --- fail-open controls ----------------------------------------------------

@test "FAIL-OPEN CONTROL: stop_hook_active short-circuits, but the same input blocks without it" {
  append_source "$REPO" src/thing/service.ts '// TODO: revisit once the API settles' >/dev/null
  gate 'done' true
  allowed
  gate 'done' false
  blocked
}

@test "FAIL-OPEN CONTROL: src/gen/ is excluded, but the same line blocks outside it" {
  mkdir -p "$REPO/src/gen"
  printf 'export const generated = 1\n' >"$REPO/src/gen/api.ts"
  git -C "$REPO" add -A && git -C "$REPO" commit --quiet -m 'generated'
  append_source "$REPO" src/gen/api.ts '// TODO: revisit once the API settles' >/dev/null
  gate 'done'
  allowed
  append_source "$REPO" src/thing/service.ts '// TODO: revisit once the API settles' >/dev/null
  gate 'done'
  blocked
}

@test "the gate never throws on a malformed payload" {
  append_source "$REPO" src/thing/service.ts '// TODO: revisit once the API settles' >/dev/null
  run run_hook clean-code-gate.mjs '{}'
  [ "$status" -eq 0 ]
  [[ "$output" == '{'* ]]
}

@test "FAIL-OPEN CONTROL: the Clean Code gate needs the opt-in marker" {
  # findRepoRoot looks for .claude/clean-code-gate, so a repo without it is never gated.
  append_source "$REPO" src/thing/service.ts '// TODO: revisit once the API settles' >/dev/null
  gate 'done'
  blocked

  rm -rf "$REPO/.claude"
  gate 'done'
  allowed
}

# --- repo resolution from a multi-repo workspace ---------------------------
#
# The gate is installed once at a workspace root, so `cwd` is routinely a
# directory that is not a repo at all. Every case below builds that shape: a
# plain parent holding child repos, some of which have adopted the hooks.
#
# `null` from resolution is a valid answer, not a failure. A repo without the
# opt-in marker has not adopted these hooks and must not be gated by them, so
# "find a repo" is the wrong goal and 2b is what keeps the fix honest.

# workspace <name> -- a NON-repo parent directory.
workspace() {
  local root="$BATS_TEST_TMPDIR/$1"
  mkdir -p "$root"
  printf '%s' "$root"
}

# gate_at <cwd> <transcript-lines> [evidence] -- run the gate with an explicit
# cwd and a transcript written verbatim, so a case can control both.
gate_at() {
  local cwd="$1" lines="$2" evidence="${3:-done}"
  local tp="$BATS_TEST_TMPDIR/t.jsonl"
  printf '%s\n' "$lines" >"$tp"
  local payload
  payload=$(
    TP="$tp" CWD="$cwd" EVIDENCE="$evidence" python3 -c '
import json, os
print(json.dumps({
    "stop_hook_active": False,
    "transcript_path": os.environ["TP"],
    "cwd": os.environ["CWD"],
    "last_assistant_message": os.environ["EVIDENCE"],
}))'
  )
  run run_hook clean-code-gate.mjs "$payload"
  [ "$status" -eq 0 ]
}

@test "CASE 1: no file_path anywhere, cwd a non-repo parent, work in an adopting child -> evaluates" {
  local ws child
  ws=$(workspace ws1)
  child="$ws/adopting"
  new_ts_repo "$child"
  append_source "$child" src/thing/service.ts '// TODO: revisit once the API settles' >/dev/null

  gate_at "$ws" '{"message":{"content":[{"type":"text","text":"no tools here"}]}}'
  blocked
  [[ "$output" == *"todo comment"* ]]
}

@test "CASE 2: file_path entries present but none in an adopting repo, work in an adopting child -> evaluates" {
  local ws child stray
  ws=$(workspace ws2)
  child="$ws/adopting"
  new_ts_repo "$child"
  append_source "$child" src/thing/service.ts '// TODO: revisit once the API settles' >/dev/null
  stray="$ws/notes"
  mkdir -p "$stray"
  printf 'notes\n' >"$stray/note.md"

  gate_at "$ws" "$(tool_use Write "$stray/note.md")"
  blocked
  [[ "$output" == *"todo comment"* ]]
}

@test "CASE 2b: same shape but the child has NO opt-in marker -> allows, because it never opted in" {
  local ws child stray
  ws=$(workspace ws2b)
  child="$ws/not-adopting"
  new_ts_repo "$child"
  rm -f "$child/.claude/clean-code-gate"
  append_source "$child" src/thing/service.ts '// TODO: revisit once the API settles' >/dev/null
  stray="$ws/notes"
  mkdir -p "$stray"
  printf 'notes\n' >"$stray/note.md"

  gate_at "$ws" "$(tool_use Write "$stray/note.md")"
  allowed
}

@test "CASE 3: an Edit file_path inside an adopting repo resolves to that repo" {
  local ws child
  ws=$(workspace ws3)
  child="$ws/adopting"
  new_ts_repo "$child"
  append_source "$child" src/thing/service.ts '// TODO: revisit once the API settles' >/dev/null

  gate_at "$ws" "$(tool_use Edit "$child/src/thing/service.ts")"
  blocked
  [[ "$output" == *"todo comment"* ]]
}

@test "CASE 5: a READ-ONLY file_path in an adopting repo carrying someone else's changes must not nominate it" {
  local ws read_only edited
  ws=$(workspace ws5)
  read_only="$ws/other-work"
  new_ts_repo "$read_only"
  # Pre-existing uncommitted work that this turn did not make.
  append_source "$read_only" src/thing/service.ts '// TODO: not this turn' >/dev/null
  edited="$ws/plain"
  mkdir -p "$edited"
  printf 'x\n' >"$edited/file.md"

  # The turn READ the repo with changes and WROTE somewhere with no opt-in marker.
  gate_at "$ws" "$(tool_use Read "$read_only/src/thing/service.ts")
$(tool_use Write "$edited/file.md")"
  allowed
}

@test "CASE 4: nothing changed anywhere -> allows" {
  local ws child
  ws=$(workspace ws4)
  child="$ws/adopting"
  new_ts_repo "$child"

  gate_at "$ws" '{"message":{"content":[{"type":"text","text":"no tools here"}]}}'
  allowed
}

# --- the turn's own work, not the branch's -----------------------------------

@test "a turn that only read the repo is not asked to dispose of the branch's candidates" {
  # `origin/HEAD...HEAD` is the whole branch, so a session that only cd'd into a
  # checkout used to collect every candidate on whatever branch it was standing
  # on. cwd is still the repo here, so resolveRepoRoot step 2 nominates it.
  append_source "$REPO" src/thing/service.ts '// TODO: revisit once the API settles' >/dev/null
  local tp payload
  tp="$(transcript "$REPO" "$(tool_use Read "$REPO/src/thing/service.ts")
$(bash_tool_use 'gh pr list --state merged')")"
  payload=$(TP="$tp" REPO="$REPO" python3 -c '
import json, os
print(json.dumps({
    "stop_hook_active": False,
    "transcript_path": os.environ["TP"],
    "cwd": os.environ["REPO"],
    "last_assistant_message": "I read the service and listed some PRs.",
}))'
  )
  run run_hook clean-code-gate.mjs "$payload"
  [ "$status" -eq 0 ]
  allowed
  # POSITIVE CONTROL: the same candidate blocks once the turn is the one that
  # wrote it.
  gate 'done'
  blocked
}

# --- a workspace-root session and a finished branch ---------------------------
#
# Step 3 of resolveRepoRoot used to take any adopting repo whose branch was ahead of
# the default branch. A session that wrote no code was then handed every candidate
# on a feature branch that was already done.

# finished_branch_workspace -- a non-repo parent holding one adopting repo whose
# branch carries a committed TODO and nothing uncommitted. Prints the parent.
finished_branch_workspace() {
  local ws
  ws=$(workspace ws6)
  new_ts_repo "$ws/adopting"
  append_source "$ws/adopting" src/thing/service.ts '// TODO: revisit once the API settles' >/dev/null
  finish_branch "$ws/adopting"
  printf '%s' "$ws"
}

@test "a workspace-root session that only ran shell is not gated on a finished branch" {
  local ws
  ws=$(finished_branch_workspace)
  gate_at "$ws" "$(bash_tool_use 'gh pr list --state merged')"
  allowed
  # POSITIVE CONTROL: the same repo blocks once it has uncommitted work. Without
  # this the allow above would pass just as well against a gate that ignored step 3.
  append_source "$ws/adopting" src/thing/service.ts '// TODO: and this too' >/dev/null
  gate_at "$ws" "$(bash_tool_use 'gh pr list --state merged')"
  blocked
  [[ "$output" == *"todo comment"* ]]
}

@test "a workspace-root Bash command naming a file on the finished branch is still gated" {
  local ws
  ws=$(finished_branch_workspace)
  gate_at "$ws" "$(bash_tool_use "sed -i '' s/x/y/ src/thing/service.ts")"
  blocked
}

@test "a changed file the gate does not check does not hide a later repo with real source work" {
  # `.find` stops at the first repo step 3 accepts. A changed lockfile is work to
  # git, but the gate narrows it to nothing, so it must not be what step 3 picks.
  local ws
  ws=$(finished_branch_workspace)
  mv "$ws/adopting" "$ws/b-adopting"
  new_ts_repo "$ws/a-lockfile"
  printf '{ "name": "changed" }\n' >"$ws/a-lockfile/package.json"
  append_source "$ws/b-adopting" src/thing/service.ts '// TODO: and this too' >/dev/null
  gate_at "$ws" "$(bash_tool_use 'gh pr list --state merged')"
  blocked
  # POSITIVE CONTROL: with no uncommitted source work in b-adopting, the same
  # workspace is allowed, so the block above came from b-adopting.
  git -C "$ws/b-adopting" checkout --quiet -- .
  gate_at "$ws" "$(bash_tool_use 'gh pr list --state merged')"
  allowed
}

@test "an unreadable transcript keeps the old repo choice in a workspace, it does not wave the turn through" {
  local ws
  ws=$(finished_branch_workspace)
  gate_at "$ws" 'plain text, not JSONL'
  blocked
}

# --- the gate's own feedback is not evidence -----------------------------------

@test "the gate's own feedback template does not count as a disposition on the next stop" {
  # The template line reads `file:line principle — fixed|keeping|n/a: <why>`, which
  # parses as a `fixed` disposition. Left in the transcript it cleared the next stop.
  local line
  line=$(append_source "$REPO" src/thing/service.ts '// TODO: revisit once the API settles')
  gate_at "$REPO" "$(tool_use Edit "$REPO/src/thing/service.ts")"
  blocked
  local template
  template=$(printf 'CLEAN CODE\n  src/thing/service.ts:%s todo comment — fixed|keeping|n/a: <why>' "$line")
  gate_at "$REPO" "$(tool_use Edit "$REPO/src/thing/service.ts")
$(hook_feedback "$template")"
  blocked
  # POSITIVE CONTROL: the same text written by the turn is a disposition.
  gate_at "$REPO" "$(tool_use Edit "$REPO/src/thing/service.ts")" "$template"
  allowed
}

# --- answers that were already valid -------------------------------------------
#
# The gate once blocked three stops in a row on one PR. Every item had a reasoned
# `keeping`, and every block was the gate failing to read or match it, or raising
# code the change had not made worse.

# long_function <name> <body-lines> [prefix] -- a function with distinct body lines,
# so the duplication and magic-number detectors stay quiet. Give two functions in one
# file different prefixes, or their bodies are a duplication candidate.
long_function() {
  local name="$1" count="$2" prefix="${3:-step}" i
  printf 'export function %s() {\n' "$name"
  for ((i = 1; i <= count; i++)); do printf '  const %s%s = %s\n' "$prefix" "$i" "$((i % 10))"; done
  printf '}\n'
}

# commit_base -- commit the fixture's worktree, so what follows is the change.
commit_base() {
  git -C "$REPO" add -A
  git -C "$REPO" commit --quiet -m 'base'
}

# rewrite <awk program> -- rewrite service.ts in place.
rewrite() {
  local file="$REPO/src/thing/service.ts"
  awk "$1" "$file" >"$file.tmp" && mv "$file.tmp" "$file"
}

line_of() { grep -n "$1" "$REPO/src/thing/service.ts" | head -1 | cut -d: -f1; }

@test "a disposition with its path in backticks or bold is read" {
  # Markdown wraps a path in backticks by habit. The backtick after `:66` sat where
  # the parser needed a space, and a correct answer read as "has no disposition".
  local line
  line=$(append_source "$REPO" src/thing/service.ts '// TODO: revisit once the API settles')
  gate "$(printf 'CLEAN CODE\n- `src/thing/service.ts:%s` todo comment - keeping: tracked in the backlog as ENG-1234' "$line")"
  allowed
  gate "$(printf 'CLEAN CODE\n- **src/thing/service.ts:%s** todo comment - keeping: tracked in the backlog as ENG-1234' "$line")"
  allowed
}

@test "the template lists every candidate, not the first six" {
  # Not `lines`: bats overwrites that array on every `run`.
  local todo_lines=() i
  for i in 1 2 3 4 5 6 7 8; do
    todo_lines+=("$(append_source "$REPO" src/thing/service.ts "// TODO: tracked item $i")")
  done
  gate 'done'
  blocked
  # The template row, not the candidate row: that one reads `:N [todo comment]`.
  [[ "$output" == *"src/thing/service.ts:${todo_lines[6]} todo comment"* ]]
  [[ "$output" == *"src/thing/service.ts:${todo_lines[7]} todo comment"* ]]

  local answer='CLEAN CODE'
  for i in "${todo_lines[@]}"; do
    answer+=$(printf '\nsrc/thing/service.ts:%s todo comment - keeping: tracked in the backlog as ENG-1234' "$i")
  done
  gate "$answer"
  allowed
}

@test "candidates past the cap are counted, not silently dropped" {
  local i
  for i in $(seq 1 14); do
    append_source "$REPO" src/thing/service.ts "// TODO: tracked item $i" >/dev/null
  done
  gate 'done'
  blocked
  [[ "$output" == *"and 2 more past the cap of 12, not listed and not checked"* ]]
}

@test "one changed line inside an old long function is not a candidate, but growing it is" {
  long_function build 50 >>"$REPO/src/thing/service.ts"
  commit_base
  rewrite '{ sub(/const step20 = 0/, "const step20 = 1"); print }'
  gate 'done'
  allowed

  # POSITIVE CONTROL: a line added inside it makes it longer, which is this change's doing.
  rewrite '{ print } /const step20 = 1/ { print "  const extra = 3" }'
  gate 'done'
  blocked
  [[ "$output" == *"one level of abstraction"* ]]
}

@test "one changed line inside an old four-argument function is not a candidate" {
  printf 'export function build(a: string, b: string, c: string, d: string) {\n  const joined = 1\n}\n' \
    >>"$REPO/src/thing/service.ts"
  commit_base
  rewrite '{ sub(/joined = 1/, "joined = 2"); print }'
  gate 'done'
  allowed

  # POSITIVE CONTROL: a fifth parameter is this change's doing.
  rewrite '{ sub(/d: string\)/, "d: string, e: string)"); print }'
  gate 'done'
  blocked
  [[ "$output" == *"takes 5 arguments"* ]]
}

@test "a new long function added above an old one of the same name is a candidate" {
  # Pairing by name and position gave the new one the old one's length, so it hid.
  long_function render 50 >>"$REPO/src/thing/service.ts"
  commit_base
  rewrite 'NR == 1 { print "export function render() {"; for (i = 1; i <= 48; i++) print "  const early" i " = " (i % 10); print "}" } { print }'
  gate 'done'
  blocked
  [[ "$output" == *"src/thing/service.ts:1 [one level of abstraction]"* ]]
}

@test "an answer naming its function still matches after the code above it moves" {
  long_function build 50 >>"$REPO/src/thing/service.ts"
  local start answer
  start=$(line_of 'function build')
  answer=$(report src/thing/service.ts "$start" 'one level of abstraction (build)' keeping 'it reads top to bottom as one pass')
  gate "$answer"
  allowed

  rewrite 'NR == 1 { print "export const offsetA = 1"; print "export const offsetB = 2" } { print }'
  gate "$answer"
  allowed

  # CONTROL: the same answer by line alone no longer matches the moved function.
  gate "$(report src/thing/service.ts "$start" 'one level of abstraction' keeping 'it reads top to bottom as one pass')"
  blocked
}

@test "a function name answers only one candidate: two long functions of one name need their lines" {
  long_function render 50 >>"$REPO/src/thing/service.ts"
  printf 'export class Panel {}\n' >>"$REPO/src/thing/service.ts"
  long_function render 50 other >>"$REPO/src/thing/service.ts"
  local first second
  first=$(line_of 'function render')
  second=$(grep -n 'function render' "$REPO/src/thing/service.ts" | tail -1 | cut -d: -f1)
  gate "$(report src/thing/service.ts "$first" 'one level of abstraction (render)' keeping 'it reads top to bottom as one pass')"
  blocked
  [[ "$output" == *"service.ts:${second} (one level of abstraction) has no disposition"* ]]
}

@test "one word per concept is raised on the line that brings in the second word" {
  append_source "$REPO" src/thing/service.ts 'export const getUser = (id: string) => id' >/dev/null
  commit_base
  append_source "$REPO" src/thing/service.ts "import { z } from 'zod'" >/dev/null
  local line
  line=$(append_source "$REPO" src/thing/service.ts 'export const fetchUsers = (ids: string[]) => ids')
  gate 'done'
  blocked
  [[ "$output" == *"src/thing/service.ts:${line} [one word per concept]"* ]]
}

@test "a member, a key, a type field, a string or a longer word is not a second word for one concept" {
  # `Map.get`, `'page-load'`, `loading` and a `get:` field were each counted as a
  # second word for `fetch`. None of them is a name this file declared.
  append_source "$REPO" src/thing/service.ts 'export const fetchUser = (id: string) => cache.get(id)' >/dev/null
  append_source "$REPO" src/thing/service.ts 'export const loading = false' >/dev/null
  append_source "$REPO" src/thing/service.ts "export const mode = { mask: 'page-load' }" >/dev/null
  append_source "$REPO" src/thing/service.ts 'export type Options = { get: boolean }' >/dev/null
  gate 'done'
  allowed

  # POSITIVE CONTROL: a second word this file declares is the finding.
  append_source "$REPO" src/thing/service.ts 'export const getUsers = () => []' >/dev/null
  gate 'done'
  blocked
  [[ "$output" == *"[one word per concept]"* ]]
}

@test "an uncommitted edit is gated in a clone with origin/HEAD, not only once committed" {
  # A `base...HEAD` range compares two commits, so the working tree was invisible in
  # any real clone. The other fixtures have no origin/HEAD and never saw this.
  git -C "$REPO" update-ref refs/remotes/origin/main "$(git -C "$REPO" rev-parse HEAD)"
  git -C "$REPO" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main
  append_source "$REPO" src/thing/service.ts '// TODO: revisit once the API settles' >/dev/null
  gate 'done'
  blocked
}

# --- a marker in an app folder of a monorepo ---------------------------------
#
# Git reports a changed file from the top of the repo, and `git show <rev>:<file>` reads from the top
# too. The gate has to use paths relative to the app for both.

# mono_gate <cwd> -- run the Stop gate in the monorepo fixture, with the app's service as the edited file.
mono_gate() {
  local tp payload
  tp="$(transcript "$MONO" "$(tool_use Edit "$MONO/apps/ui-a/src/thing/service.ts")")"
  payload="$(stop_payload "$1" "$tp" done)"
  run run_hook clean-code-gate.mjs "$payload"
  [ "$status" -eq 0 ]
}

@test "a marker in an app folder: a TODO blocks, from the monorepo root and from the app" {
  MONO="$BATS_TEST_TMPDIR/mono"
  new_monorepo_app "$MONO" ui-a
  printf '%s\n' '// TODO: revisit once the API settles' >>"$MONO/apps/ui-a/src/thing/service.ts"
  mono_gate "$MONO"
  blocked
  [[ "$output" == *"todo comment"* ]] || false
  mono_gate "$MONO/apps/ui-a"
  blocked
}

@test "a marker in an app folder: the base of a file is read from the app, not from the top of the repo" {
  MONO="$BATS_TEST_TMPDIR/mono"
  new_monorepo_app "$MONO" ui-a
  printf '%s\n' '// changed' >>"$MONO/apps/ui-a/src/thing/service.ts"
  run node --input-type=module -e "
    import { setProjectRoot } from '$(hooks_dir)/../scripts/repo.mjs'
    import { baseSource } from '$(hooks_dir)/clean-code.mjs'
    setProjectRoot(process.argv[1])
    console.log(baseSource('src/thing/service.ts').includes('reduce') ? 'read' : 'empty')
  " "$MONO/apps/ui-a"
  [ "$status" -eq 0 ]
  [ "$output" = 'read' ]
}

@test "a git failure blocks the stop once, naming it, and the retry is allowed" {
  append_source "$REPO" src/thing/service.ts '// TODO: revisit once the API settles' >/dev/null
  printf 'garbage' >"$REPO/.git/index"
  tp="$(transcript "$REPO" "$(tool_use Edit "$REPO/src/thing/service.ts")")"
  run run_hook clean-code-gate.mjs "$(stop_payload "$REPO" "$tp" 'done')"
  [ "$status" -eq 2 ]
  [[ "$output" == *'atomaut: clean-code-gate failed'* ]] || false
  gate 'done' true
  allowed
}

@test "input the gate cannot parse allows, and says the gate checked nothing" {
  run run_hook clean-code-gate.mjs 'not json'
  [ "$status" -eq 0 ]
  [[ "$output" == *'"systemMessage":"atomaut: clean-code-gate could not read its input'* ]] || false
}

@test "a file the branch created is gated, not read as a git failure" {
  # git show <base>:<file> exits non-zero for a file the base lacks. That is the answer '', not an error.
  printf 'export const made = 1\n// TODO: revisit once the API settles\n' >"$REPO/src/thing/created.ts"
  git -C "$REPO" add src/thing/created.ts
  tp="$(transcript "$REPO" "$(tool_use Write "$REPO/src/thing/created.ts")")"
  run run_hook clean-code-gate.mjs "$(stop_payload "$REPO" "$tp" 'done')"
  [ "$status" -eq 0 ]
  blocked
}

@test "a repo with no commit yet is gated, not read as a git failure" {
  git -C "$REPO" update-ref -d refs/heads/main
  append_source "$REPO" src/thing/service.ts '// TODO: revisit once the API settles' >/dev/null
  git -C "$REPO" add -A
  gate 'done'
  blocked
}

@test "a base file git cannot read is an error, and a file the base lacks is ''" {
  # baseSource read every failure of git show as a file the branch created.
  blob=$(git -C "$REPO" rev-parse HEAD:src/thing/service.ts)
  object="$REPO/.git/objects/${blob:0:2}/${blob:2}"
  chmod u+w "$object"
  printf 'garbage' >"$object"
  run node --input-type=module -e "
    import { setProjectRoot } from '$(hooks_dir)/../scripts/repo.mjs'
    import { baseSource } from '$(hooks_dir)/clean-code.mjs'
    setProjectRoot('$REPO')
    console.log(JSON.stringify(baseSource('src/thing/created.ts', 'HEAD')))
    try { baseSource('src/thing/service.ts', 'HEAD'); console.log('read') } catch { console.log('threw') }"
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = '""' ]
  [ "${lines[1]}" = 'threw' ]
}
