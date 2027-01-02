# Shared scripts

Helpers imported by this plugin's hook.

| Script | Purpose | Callers |
| ------ | ------- | ------- |
| `memory-triage.mjs` | Decides when `gh pr create` or a worktree removal stops once so the author triages memory notes: reads the command into statements, finds the repo, runs the `tool-promote-memory` scanner, counts the notes that look like the branch's work, and keeps the once-only markers (`refusal`) | `hooks/memory-triage-guard.mjs` |
| `hook-io.mjs` | Reads the hook's stdin, writes its result, and decides what a failing hook does. A copy of [atomaut's](https://github.com/hey-proxie/plugin/blob/main/plugins/atomaut/scripts/README.md) | `hooks/memory-triage-guard.mjs`, `repo.mjs` |
| `repo.mjs` | Finds the repo and runs `git` inside it. A copy of atomaut's | `memory-triage.mjs` |
