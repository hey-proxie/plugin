# Shared scripts

Helpers imported by this plugin's hooks. Nothing here is registered in
`hooks/hooks.json`, and nothing here knows what a Clean Code candidate is.

| Script | Purpose | Callers |
| ------ | ------- | ------- |
| `memory-triage.mjs` | Decides when `gh pr create` or a worktree removal stops once so the author triages memory notes: reads the command into statements, finds the repo, runs the `tool-promote-memory` scanner, counts the notes that look like the branch's work, and keeps the once-only markers (`refusal`) | `hooks/memory-triage-guard.mjs` |
| `hook-io.mjs` | Reads a hook's stdin, writes its result, carries notices to the person, and decides what a failing hook does (`readHookInput`, `emit`, `notice`, `capped`). Imports nothing from this plugin, so a hook can arm its failure handling before it loads anything that could fail | every hook |
| `repo.mjs` | Locates the repo (`projectRoot`, `setProjectRoot`, `findGitRoot`), runs `git` inside it (`git` throws on any failure but "not a repo", `gitProbe` returns null for a non-zero exit), and resolves what a diff compares against (`baseRange`, `changedPathsMatching`) | every hook, through `hooks/turn.mjs`, `hooks/clean-code.mjs` and `memory-triage.mjs` |

## Why `baseRange` exists

A Stop gate works from a diff, and deciding what to diff against is easy to get
wrong: the working tree alone, or a hardcoded `HEAD`, is emptied by a commit, and
the gate then passes a whole branch in silence.

`baseRange` answers it once, against `origin/HEAD` rather than `@{upstream}` —
the upstream of a pushed feature branch is its own remote copy, so diffing
against it reports nothing from the moment the branch is pushed. A clone made
by `git init` and `fetch` has no `origin/HEAD`, so `origin/main` and
`origin/master` are tried next. With none of them, it falls back to `HEAD` and
the hook's output carries a `systemMessage` naming `git remote set-head origin -a`.

It returns the merge-base commit, not a `origin/main...HEAD` range. A range
compares two commits, so an edit not yet committed would be invisible in any
clone with `origin/HEAD`, and the gate would wave through the turn that wrote it.

## Layout note

The plugin docs reserve `hooks/` for `hooks.json` and put helpers in `scripts/`.
`hooks/clean-code.mjs` and `hooks/turn.mjs` are helpers that predate that and
still live in `hooks/`.
