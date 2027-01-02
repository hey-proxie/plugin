# atomaut-tools hooks reference

The reasoning behind the guard. [`../README.md`](../README.md) says what ships and how to install it.
What a hook does when it fails is in [atomaut's hooks reference](https://github.com/hey-proxie/plugin/blob/main/plugins/atomaut/hooks/README.md).

## Memory triage at PR time: the guard

Agent memory is private, so a note reaches the team only when its author promotes it. The best moment is when the PR opens, while the author still remembers why a note matters.
`memory-triage-guard.mjs` stops `gh pr create` once, at PreToolUse on Bash, so the author can run
`atomaut-tools:tool-promote-memory` in PR mode. It also stops a worktree removal once, because removing a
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

Verify a change with the suite: `bats plugins/atomaut-tools/tests/memory-triage-guard.bats`. Every refusal sits
beside the allowed form next to it.

## When the guard takes too long

A hook that passes its `timeout` in `hooks.json` is non-blocking. The memory triage guard has 20
seconds, and one 15-second deadline covers every scan it runs, so it allows the command before
`hooks.json` would time it out.
