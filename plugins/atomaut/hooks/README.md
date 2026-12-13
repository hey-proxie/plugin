# atomaut hooks reference

The reasoning behind the hooks: what each one refuses, why it refuses it in that shape, and the
cases that taught it. [`../README.md`](../README.md) is the short version — what ships and how to
install it. This is the file to read before changing any of it.

> **This file changes nothing on its own.** It is documentation; the hooks are the `.mjs` files.
> Guidance only takes effect if a gate checks it or an advisory injects it. If you add a lesson, add
> it to a hook as well, or it will sit in this file being true and having no effect.

| Hook | Event | Blocks? | Does |
| --- | --- | --- | --- |
| `clean-code-context.mjs` | PreToolUse Edit/Write/MultiEdit | no | Loads the Clean Code lens for the file being edited |
| `clean-code-gate.mjs` | Stop | **yes** | Raises Clean Code candidates from the diff and requires a reasoned disposition for each |
| `memory-triage-guard.mjs` | PreToolUse Bash, ExitWorktree | once | Stops `gh pr create`, or a worktree removal, once so the author triages memory notes |

`clean-code.mjs` and `turn.mjs` are helpers, not hooks: the Clean Code detectors and report contract,
and which repo and which files a turn worked on.

## Opting in is per repo

A user-scoped plugin must not start gating every repo it happens to see. The Clean Code hooks resolve
their repo by walking up from **the file being edited** looking for `.claude/clean-code-gate` (an
empty file), and a repo without one is skipped entirely. In a monorepo, put the marker in an app's
folder to opt in that app alone: the nearest marker above the edited file wins. Nothing in the plugin
creates the marker, because a hook that wrote it would turn opting in into opting out.

The gate checks TypeScript source under a `src/` folder (`src/**/*.ts`, `src/**/*.tsx`), excluding
`src/gen/`. The memory triage guard needs no opt-in: it only ever stops a command once.

## Clean Code: principle to mechanism

`clean-code-gate.mjs` (Stop) and `clean-code-context.mjs` (PreToolUse) encode the
[`clean-code-review`](../skills/clean-code-review/) skill — _Clean Code, 2nd Edition_ — so the review does not have to be asked for. `clean-code.mjs`
holds the detectors and the report contract.

### Why this is not a linter

The skill is explicitly anti-dogma, and a threshold-blocking hook would violate the thing it encodes.
Its own rubric forbids most of what a naive linter does: do not flag every argument list over three,
do not demand decomposition past the point of clarity, do not manufacture findings, and do not flag a
deviation the book documents and accepts. The book ships an appendix in which a critic debates the
author _about over-applying these heuristics_, and records a case where the drive to make methods tiny
caused a measured 3-4x regression.

So the gate does not ask "did you review this?", because
yes is free. It raises the **candidates** a diff can be read for and requires a **disposition** —

```text
CLEAN CODE
src/x/index.ts:42 flag argument — fixed: split into two named functions
src/x/index.ts:51 command query separation — keeping: deliberate, like stack.pop(); the caller needs the removed value
src/y/index.ts:12 law of demeter — n/a: the chain runs through a DTO, so Demeter does not apply
```

It checks the _shape_: every candidate addressed, a principle cited from the book's own vocabulary
(validated against a closed list — "a finding with no traceable principle is a style preference"), and
a verdict. `fixed` needs no reason; **`keeping` and `n/a` require one.** Refusing a bare dismissal
while accepting a reasoned one is the whole trick — it is what makes a gate compatible with a book that
says an empty tier is a legitimate outcome. The gate never judges whether the call was right, because
that is the part it cannot do.

A disposition matches its candidate by file and line. Backticks and bold around the path are ignored,
because Markdown output adds them by habit. A function candidate can also name its function after the
principle, `one level of abstraction (useThing)`, and the gate's template does so. That answer still
matches when an edit above the function moves its line, as long as no other candidate in the file has
the same name and principle. Two long functions both called `render` each need their own line.

### The map

Every principle in the skill is **detected**, **injected**, or listed here as neither with the reason.
Nothing is silently dropped.

| Principle                                                                          | Mechanism                                                                                                                                    |
| ---------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------- |
| Flag arguments                                                                     | detected — boolean parameter                                                                                                                 |
| TODO / commented-out code                                                          | detected                                                                                                                                     |
| Magic numbers (Chirality)                                                          | detected — bare literal in a comparison                                                                                                      |
| Trainwrecks / Law of Demeter                                                       | detected as a _candidate_; objects vs data structures is the judgment                                                                        |
| Command Query Separation                                                           | detected as a candidate; `stack.pop()` is the accepted counter-case                                                                           |
| Limit the scope of shared data                                                     | detected — mutable state at module scope                                                                                                     |
| Meaningful names                                                                   | detected — `data`, `info`, `manager`, `helper`, …                                                                                            |
| One word per concept                                                               | detected — get/fetch/retrieve, delete/remove/destroy within a file, on the added line that brings in the second word; declared names and plain calls only, not members (`map.get`), keys, type fields or strings |
| Small functions, one level of abstraction                                          | detected — body over 45 lines, and only when the change made it longer than at the merge base                                                 |
| One thing                                                                          | detected — nesting deeper than 4, and only when the change made it deeper                                                                    |
| Arguments (≤3)                                                                     | detected at 4+, phrased as the heuristic it is, and only when the change added one; a destructured props object counts as one                 |
| No duplication                                                                     | detected — 6 identical added lines in two places                                                                                              |
| Stale / lying comments                                                             | **detected and blocked outright** — a comment naming a symbol or file that is not there. The one comment failure the skill calls a Must Fix  |
| Mandated / redundant comments                                                      | detected — a one-line docblock whose significant words are already the next line's, which is the header a comment sweep leaves behind         |
| Comment volume                                                                     | neither — deliberately. See below                                                                                                            |
| Confirmability / F.I.R.S.T. Timely                                                 | detected — a new exported function with no colocated test, asking which of the book's four reasons applies rather than for a coverage number |
| Concurrency (all of it)                                                            | injected when the edit touches async or shared state; the structural checks are detected via shared module state                              |
| F.I.R.S.T., AAA, Single Act Rule, clean tests, coupling tests to production        | injected on `*.test.ts(x)`                                                                                                                   |
| Dependency Rule, wrapping third-party code, boundary tests, rigid/fragile/immobile | injected on `contract/`, `queries/`, `utils/`                                                                                                |
| Stepdown Rule, PINCH, comments good vs bad, output arguments                       | injected on every source file                                                                                                                |
| SRP (actors), accidental duplication, OCP, LSP, ISP, DIP                           | injected — "which actor would ask for this change" is not readable from a diff                                                               |
| Objects vs data structures, hybrids, feature envy, hidden responsibilities         | injected — depends on whether a type is an object or a DTO                                                                                   |
| Component cohesion (REP/CCP/CRP), Main Sequence                                    | neither — a package-boundary judgment, and the book calls the metrics "mainly theoretical aids"                                              |
| Acceptance tests, mutation testing                                                 | neither — process, not diff-readable                                                                                                         |
| Viscosity (slow builds/tests)                                                      | neither — a property of the toolchain; `lint-staged` already measures it in CI                                                               |
| Don't refactor speculatively                                                       | encoded as restraint: candidates only fire on lines the change touched, and a reasoned `keeping` passes                                      |

### Verifying it

Every case below has been run. The two that matter most are the last two, because a gate that silently
misfires is worse than none:

```bash
export CLAUDE_PROJECT_DIR="$PWD"

# advisory: expect a lens + the anti-dogma calibration
echo '{"tool_name":"Edit","tool_input":{"file_path":"'$PWD'/src/<something>/index.ts","new_string":"x"}}' \
  | node $PLUGIN/clean-code-context.mjs

# gate: expect allow on a clean tree
echo '{"cwd":"'$PWD'","last_assistant_message":"done"}' | node $PLUGIN/clean-code-gate.mjs
```

| Case                                                        | Expected                                                       |
| ----------------------------------------------------------- | -------------------------------------------------------------- |
| clean tree                                                  | allow                                                          |
| a realistic small edit (a doc comment added)                | allow — no noise, or the gate gets bypassed                    |
| TODO, boolean flag, commented-out code, `data`, 4 arguments | block, one candidate each                                      |
| dispositions with bare reasons (`keeping: no`)              | **block** — "a reasoned rejection passes, a bare one does not" |
| a disposition citing an invented principle                  | **block** — not in the book's vocabulary                       |
| dispositions all reasoned                                   | allow                                                          |
| a comment naming a renamed symbol or a moved file           | **block**, on its own, no disposition offered                  |
| a new exported function with no colocated test              | block until one of the four reasons is named                   |

### There is no comment-density check, on purpose

An earlier version raised a candidate when comments passed 25% of the added lines. It was removed
because nothing in the source supports it and because it produced the wrong behaviour twice, in
opposite directions, on one PR.

The second edition is explicit that reading the Comments chapter as "write no comments" means not
having read it, and it prints Ousterhout's dissent at length arguing interface comments are
irreplaceable. Both authors sign up to a narrower rule: implementation code needs a comment where
the code is nonobvious. A percentage cannot test that. It counts comments instead of reading them,
so the only way to answer it is to delete until the number drops — which is how a diff loses the
two comments that were carrying something real while keeping twelve that restate their own line.

What the book does name is the header that restates its declaration ("Redundancy and Imprecision",
"Mandated Comments", "Scary Noise"). That is testable, so that is what is detected. A `*.types.ts`
prop doc and a docblock saying anything the signature cannot are both left alone.

### The lying-comment check is deliberately narrow

Its first version asked whether a backticked symbol "appears anywhere else in this file". Measured
against 105 known-good files, that produced **69 false positives** — because comments name external
symbols constantly (`useSuspenseQuery`, `throwOnError`, `hostnames`), and a within-file check reads
every one of those as a lie. This branch of the gate blocks outright with no disposition offered, so it
cannot afford that: an unworkable gate gets deleted, and then nothing is checked.

It now catches exactly the two cases that actually happened:

1. a backticked **path that does not resolve** — tried against every ancestor of the referring file,
   because comments legitimately write a path relative to their feature (`contract/dashboard/index.ts`
   from inside `src/features/analytics/`), and rejected when it resolves outside the repo;
2. a backticked **symbol this same diff deleted** from the code while a comment kept naming it.

Both are measured at zero false positives over the same 105 files.

### Seven bugs found by auditing it, all of which had shipped

Worth reading before changing any of this — most were silent, and two made the gate useless in ways
that look identical to it working:

- **The gate crashed on its own allow path.** When the dispositions passed and only the
  untested-exports branch fired, `verified.reason` was undefined and the hook threw. A Stop hook that
  throws is _non-blocking_, so the crash silently waved every turn through — indistinguishable from
  success, which is the worst failure a gate has. Assert the allow paths, not just the blocks.
- **A transcript is JSONL**, so a report written in one message is one physical line with escaped
  newlines. `parseCleanCodeReport` restores them before splitting; without it every
  row concatenates into one unmatchable string and a complete report reads as
  no report at all.
- **Stripping comments collapsed line numbers.** `stripComments` replaced a multi-line block with a
  single space, so a signature on line 6 was reported as line 3. Because dispositions are matched _by
  line_, a correct disposition citing the real line could never match — the gate was unsatisfiable.
  Every replacement must preserve the newline count.
- **Only unstaged changes were read.** `addedLines` used `git diff`, so `git add` followed by finishing
  found zero added lines, raised zero candidates and allowed. It diffs against the merge base now.
- **A stale comment satisfied its own check.** Testing "is this symbol still present?" against the raw
  source finds the symbol _in the stale comment naming it_. The test runs against the source with
  comments stripped, so the question is whether it survives in the **code**.
- **The untested-export check fired on deliberate fixtures.** `panel-fixture.ts` and `query-fixture.ts`
  hold no assertions by design. It now considers only `index.*` modules — a unit here is a folder with
  an index — and accepts a test in the same directory _or its parent_, because genuinely cross-cutting
  suites live at the folder root (`contract/degrade-semantics.test.ts`).
- **One duplication was reported twice.** A sliding window over a 7-line repeat raised it at 2/12 _and_
  3/13, so the same finding had to be disposed of twice. Overlapping windows are collapsed — a padded
  report is exactly what the skill means by "do not manufacture findings".

And one from the plugin port itself, in the same family: a brace-less arrow
(`const isEmpty = (x) => x.length === 0`) never opens a body, so the function scanner ran on and
adopted the _next_ function's braces as its own — reporting a one-line arrow as long and deeply nested,
against line numbers belonging to other code.

### Five more, from one pull request

One PR was blocked on three stops in a row. Every item had a reasoned `keeping`, and every block was
the gate's fault:

- **A path in backticks did not parse.** In `` `src/x.ts:66` ``, the character after the line number
  was a backtick, not a space, so a correct answer read as "has no disposition".
- **The template stopped at six candidates while the check covered all of them.** The seventh and
  eighth were "missing", and no message said they had been asked for. The template now lists every
  candidate, and the gate says how many it left out past its cap of 12.
- **One changed line flagged a whole old function.** Length, nesting and argument count were raised
  when any added line fell inside the function. Changing one option value in a 57-line hook raised the
  hook. They are now compared with the same function at the merge base, and raised only if the change
  made it worse. A name that occurs a different number of times than at the base is judged as new,
  because position cannot say which one is which.
- **Answers matched by line only.** When code moved, a correct earlier answer stopped matching.
- **One word per concept put its flag on the first added line**, an import. It also counted `Map.get`,
  the API field `read_mask` and the string `'page-load'` as this file's words. It now reads only
  names declared with `const`, `let`, `var` or `function` and plain calls, by their first camelCase
  word (so `loading` is not `load`), and flags the added line that brings in the second word.

And one in `baseRange`, behind the Stop gate: it returned an `origin/main...HEAD` range. A range
compares two commits, so in any clone with `origin/HEAD` an edit not yet committed was invisible, and
the turn that wrote it was waved through. The fixtures had no `origin/HEAD`, so every test diffed
against `HEAD` and passed. It now returns the merge-base commit, which git compares with the working
tree.

## Memory triage at PR time: the guard

Agent memory is private, so a note reaches the team only when its author promotes it. The best moment is when the PR opens, while the author still remembers why a note matters.
`memory-triage-guard.mjs` stops `gh pr create` once, at PreToolUse on Bash, so the author can run
`atomaut:tool-promote-memory` in PR mode. It also stops a worktree removal once, because removing a
worktree deletes the notes it holds. Its rules live in
[`../scripts/memory-triage.mjs`](../scripts/memory-triage.mjs).

It is a hook, not a step in a workflow skill, because a hook sees most routes to a PR: a skill, a subagent, or a person's own command.

| Case | What the guard does |
| --- | --- |
| `gh pr create` on a branch with notes that look like its work | Writes a marker for the repo and branch, then refuses once |
| The same command again | Passes |
| No such notes, a scan that fails or runs late, or a marker that cannot be written | Passes without a word |
| A subagent runs it | Refuses once, and tells the subagent not to open the PR and not to retry, but to report back to its caller, which runs the triage. A subagent cannot ask the person |
| `ATOMAUT_SKIP_MEMORY_TRIAGE=1` in the environment, or in front of the command | Passes |
| `gh pr ready`, `gh pr view`, `gh pr create --help`, any other command | Not looked at |
| `git worktree remove <path>`, or `ExitWorktree` with `remove`, on a linked worktree that holds notes removal would delete | Writes a marker for the worktree, then refuses once. A subagent is told to report back, as above |

The marker is written before the refusal, so the retry always passes. A run with no person to answer
therefore costs one turn and never stalls. A scan that fails allows the command silently. An error in
the hook allows it too, and tells the person in a `systemMessage` (`readHookInput('advisory')`), so a
broken guard is seen, not silent.

**Which notes count.** The auto-memory folder is shared by every repo and branch of a workspace, so a
date alone counts other work: a branch cut days earlier can count notes from many sessions, none of them the current one. The guard counts a note only when it is untriaged,
changed since the branch started, and one of these: first saved by the session that opens the PR, in
this repo's own `agent-memory-local`, or its text names the branch or its ticket. Personal agent memory
never counts. The refusal says how many notes look like the work, and how many untriaged notes the
skill will list in all, because the skill lists every one and many may come from other work.

**Which memory folder.** The scan runs from the folder the session started in, so its
`agent-memory-local` store is read. Claude Code names the auto-memory folder after the repo root when the
session is in a repo, so a subfolder or a worktree shares its repo's folder, and after the session folder
when it is not in a repo. The guard computes that name (every non-alphanumeric character becomes `-`) and
passes `--project=<name>` when `~/.claude/projects/<name>/memory` exists. The scan matches by "contains",
so the guard keeps only notes whose `scope` is exactly `auto:<name>`, and the refusal tells the skill to
do the same. With no such folder, auto-memory notes do not count, and only the repo's local stores are
scanned.

**Which repo.** A session often starts in a folder that is not a repo, such as a workspace folder holding several. The guard splits
the command into statements, leaving quoted text and heredoc bodies alone, so `grep "x; gh pr create"` is
not a PR. It reads the `cd` and `pushd` statements before `gh pr create`, including `cd X 2>/dev/null`, a
brace group and a subshell, whose `cd` ends with it. The `cd` has not run when the hook fires, so the
`cwd` field alone is the folder from before it (checked against real hook inputs). A `cd`
that needs the shell, such as `cd "$X"`, `cd -` or `cd X $(cmd)`, passes, because the guard never guesses
a repo. Only `cd` counts: `gh` runs in the working folder, and `git -C` does not move it. The command is
also seen after `env`, `time`, `command`, `exec`, `nohup`, `NAME=value`, `then` and `do`, and inside
`$(...)`.

**The worktree guard.** Subagent local memory is written under the folder the session started in. If that
folder is a worktree, removing the worktree deletes the notes. The guard refuses `git worktree remove` and
`ExitWorktree` with `remove` once per worktree. It scans with `--scope local --include-marked
--include-user` and counts every note that is not promoted, because a note kept private, or one about the
user, stays in the worktree and goes with it. Only a promoted note has a copy elsewhere. A person who keeps
a note private must move it out of the worktree. For `ExitWorktree` the worktree is the folder the session
is in, found from `cwd` even in a subfolder (checked against real hook inputs: the hook's `cwd` was the worktree, and
the input was `{"action":"remove","discard_changes":true}`). A main checkout has a `.git` folder, not a
`.git` file, so it passes. `ATOMAUT_SKIP_MEMORY_TRIAGE=1` passes it, and in front of a Bash command too.

**Where it remembers.** A file per repo, branch and branch instance, or per worktree and worktree
instance, under `${CLAUDE_PLUGIN_DATA}/memory-triage/`. The instance is the branch's oldest reflog entry,
or the `.git` file's inode, birth time and target, so a branch deleted and made again, or a worktree
removed and made again at the same path, is asked again. The file is created with the exclusive flag, so
two parallel calls cannot both be refused. The Claude Code docs say the folder survives plugin updates. A
plugin hook receives the variable (checked in a real session).

**Not covered.** Deleting a worktree with `rm`. A PR opened through the API or the web page. A project script such as one that wraps `gh pr create`. The guard cannot tell a headless
run from an interactive one, and does not need to, because the retry always passes.

Verify a change with the suite: `bats plugins/atomaut/tests/memory-triage-guard.bats`. Every refusal sits
beside the allowed form next to it.

## Conformance with the hooks reference

Checked against [the hooks reference](https://code.claude.com/docs/en/hooks), not from memory. Two
things it settled and one it caught:

- **`additionalContext` is valid on `PreToolUse`** (`hookSpecificOutput.hookEventName` +
  `additionalContext`), so the advisory hook's injected context does reach the model. It is documented
  as appearing "next to the tool result".
- **`decision: "block"` + `reason` is the Stop contract**, and a Stop hook is overridden after
  blocking eight times in a row without progress. `stop_hook_active` is checked first, as required.
- **`transcript_path` lags.** The reference is explicit: it "is written asynchronously and may lag the
  in-memory conversation, so it may not yet include the current turn's most recent messages when a
  hook fires", and Stop hooks that need the turn's final assistant text should use
  **`last_assistant_message`**. A gate that read only the file would race a report written in the
  final message, and block a turn that did everything right. The gate searches the transcript **and**
  `last_assistant_message`.

**Exec form, not shell form.** `hooks.json` passes each script path in `args` rather than
interpolating it into a shell command:

```json
{ "type": "command", "command": "node", "args": ["${CLAUDE_PLUGIN_ROOT}/hooks/clean-code-gate.mjs"] }
```

The reference prefers this whenever a command contains a path placeholder, and the CLI itself
confirms both halves of the contract in its own strings: the validation message `Exec form treats
"command" as a single executable name; move the rest into "args". Example: { "command": "node",
"args": ["script.js"] }`, and `Path placeholders … are substituted per-element as plain strings, so
paths with quotes, $, or backticks never reach a shell parser`. Shell form put the path through a
shell parser, where correctness depended on the quoting being right.

## What a gate is allowed to blame you for

The Stop gate answers two questions, and getting either wrong produces a false report that teaches
people to ignore the gate.

**Which repo?** `resolveRepoRoot` tries three things in order: the last repo this turn _edited_, the
repo the session started in, then an adopting repo directly under `cwd` that has work in it. A repo
the turn only _read_ is never nominated at any step. Reading three files in a repo with unrelated
uncommitted work once produced three failures against work the turn never touched.

**Which files in it?** The diff behind the gate runs from the merge base with `origin/HEAD` to the
working tree, which is the whole branch: every commit anyone landed on it, on any day, and every edit
not yet committed. That reach is deliberate, and it is what keeps the gate alive once a turn
commits its work. What it cannot do on its own is tell this turn's work
from the branch's history.

So `narrowToTurn` intersects it with the paths this turn actually touched, taken from the transcript:
a path written by `Edit`, `Write`, `MultiEdit` or `NotebookEdit`, or named in a `Bash` command. The
`Bash` half is not optional. Under bypass-permissions the encouraged way to change a file is a shell
command, which records no `file_path`, so narrowing on the edit tools alone would switch the gate
off for exactly that workflow. Substring matching command text is coarse in the safe direction: a
path a command merely mentions counts as touched.

A transcript that parses as no JSON at all is deliberately **not** narrowed. That is not evidence the
turn wrote nothing, and a gate that cannot read its evidence keeps the behaviour it had rather than
waving the turn through. Step 3 follows the same rule: it picks a repo as it did before narrowing,
by any change or any branch commit.

The step 2 bug that narrowing closes: a session writing Linear status updates ran
`cd <repo> && gh pr list`, which left the Bash cwd inside a checkout sitting on a feature branch.
Step 2 nominated that repo, the branch diff handed the gate three files whose PR had already merged,
and the turn was blocked twice over code it never opened. One `cd` for a read-only command armed the
gate for the rest of the session.

**Step 3 uses a wider test.** Step 3 exists _because_ the edits went through Bash and left no path
anywhere, so a written or named path alone would delete the case it was written for. Such an edit is
still in the working tree, so a file also counts when it has uncommitted changes (tracked files, working
tree and index). Step 3 picks a repo only when it has an uncommitted file, or a branch file that a shell
command names, and only among the paths the calling gate checks. Being ahead of the default branch is
not work. A workspace-root session that wrote no code was once blocked on a feature branch that was
finished and waiting for review.

Known gaps in step 3:

- A Bash edit that is already committed, whose command does not contain the file's repo-relative path.
  For example `cd r/src/thing && sed ... index.ts`, or a repo-wide formatter. Before narrowing, the
  branch diff caught this turn. Steps 1 and 2 accept the same gap.
- Uncommitted edits count whoever made them. A second session that leaves one in the same repo
  can block a Bash-only turn.
- A new file that git does not track yet, written through Bash, is invisible to the gate at every
  step. Its file lists come from `git diff`, which never lists an untracked file, so no choice of
  repo can bring it into the gate. Before this change the repo was still picked and the gate still
  allowed the turn. Not fixed here. It needs the lists and the diff checks to learn about untracked
  files, which belongs with the unstaged-edit gap above.

**The gate's own feedback is not evidence.** The gate searches the transcript text, and a block's
feedback is written into it as a `Stop hook feedback:` entry carrying a `fixed|keeping|n/a` template.
`withoutHookFeedback` drops those entries before the gate looks for evidence. Without it the first
block supplied the evidence for the second: the template parsed as a passing `fixed` disposition.

## Verifying a change to these hooks

A hook that fails to launch is _silent_ — a Stop hook that errors is a non-blocking error, so the turn
just ends and nothing gates it. Never infer firing from the absence of a block: a broken hook and a
satisfied gate look identical from inside the session.

A hook that launches and then fails is not silent. `readHookInput` in `scripts/hook-io.mjs` takes a
failure mode, and handles an uncaught error and stdin that is not a JSON object by that mode. Each
hook imports only `hook-io.mjs` statically and loads its other modules with `await import()` after
`readHookInput`, so a module that fails to load is an uncaught error too:

| Mode | Hooks | An uncaught error | Stdin it cannot parse |
| --- | --- | --- | --- |
| `guard` | none today | Exit 2: the command is refused | Exit 2: the command is refused |
| `gate` | `clean-code-gate` | Exit 2: the stop is blocked once | Allowed, with a `systemMessage` |
| `advisory` | `clean-code-context` and `memory-triage-guard` | Allowed, with a `systemMessage` | Allowed, with a `systemMessage` |

A gate blocks only once for a bug. The retry carries `stop_hook_active`, which the gate checks before
it can throw again, so a bug costs one extra turn. Stdin a gate cannot parse is allowed, because
without `stop_hook_active` a block could repeat until Claude Code overrides it. `git` failures count as
errors: `git()` in `scripts/repo.mjs` returns `''` only when no folder above holds a `.git`, and throws
on anything else. git runs without the variables `git rev-parse --local-env-vars` lists, so a hook
started from a git hook or `rebase --exec` reads the right repo.

Two failures still allow. A syntax error in `hook-io.mjs` or in the hook file itself exits 1 before
any handler exists. A hook that passes its `timeout` in `hooks.json` is non-blocking. The memory
triage guard has 20 seconds, and one 15-second deadline covers every scan it runs, so it allows the
command before `hooks.json` would time it out.

Edits to the scripts take effect on the next invocation. A plugin's `hooks.json` is read when the
plugin loads, so changing the wiring needs a fresh session, not a file save.

Verify deliberately:

1. Insert a sentinel **after the shebang** in `clean-code-context.mjs`:
   `appendFileSync('/tmp/hook-fired.txt', 'fired\n')`

   Not before it. `#!` is only a comment on line 1, so prepending pushes the shebang to line 2 and the
   script dies with `SyntaxError: Invalid or unexpected token` — which looks exactly like "the hook
   never fired", and has produced two confidently wrong diagnoses.

2. **Check the instrumented script standalone first**: `echo '{}' | node clean-code-context.mjs`,
   then confirm the sentinel file exists. A negative result from an unverified probe is worth nothing.

3. Edit any `.ts` under `src/` of an opted-in repo, then `cat /tmp/hook-fired.txt`.

4. Remove the sentinel.

`claude -p "Reply with exactly: OK"` is the quick way to drive this: it loads config fresh, fires
`Stop`, and needs no interactive session.
