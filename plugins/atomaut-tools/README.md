# atomaut-tools

The tools of `atomaut` that a ticket session does not use, as a plugin of their own: a session that
enables only `atomaut` does not list them. The repository is public, so nothing here depends on it.

## Install

```text
/plugin marketplace add hey-proxie/plugin
/plugin install atomaut-tools@hey-proxie
```

For ticket sessions, add `atomaut-tools@hey-proxie` to the board's `tickets.plugins`.

`tool-promote-memory` can file a note as a ticket with `atomaut:create-ticket`, so install
`atomaut` too for that route.

## Skills

| Skill | Use when |
| --- | --- |
| [`tool-promote-memory`](skills/tool-promote-memory/) | Private Claude memory notes need triage: before opening a PR, before removing a worktree, or on request. Shows one note at a time and routes each to delete, keep private, ticket, plugin PR, repo rule, doc or code comment. Never deletes without confirmation. |
| [`tool-playwright-cli`](skills/tool-playwright-cli/) | You need raw `playwright-cli` commands to drive a browser. Adapted from the skill `@playwright/cli` installs (Apache License 2.0), with rules for a machine shared by several agents. |

## Hooks

| Hook | Event | Blocks? | Does |
| --- | --- | --- | --- |
| `memory-triage-guard.mjs` | PreToolUse Bash, ExitWorktree | once | Stops `gh pr create` once per repo and branch when memory notes were written on it, and a worktree removal once when the worktree holds untriaged notes, so the author runs `atomaut-tools:tool-promote-memory`. The retry always passes, and `ATOMAUT_SKIP_MEMORY_TRIAGE=1` skips it |

[`hooks/README.md`](hooks/README.md) has the reasoning behind the guard.

## Tests

The tests are [bats](https://github.com/bats-core/bats-core) suites. They need `node`, `jq`,
`python3` and `git`:

```bash
bats plugins/atomaut-tools/tests
```

`scripts/hook-io.mjs`, `scripts/repo.mjs` and `tests/helpers/git-env.bash` are copies of the files
in `atomaut`: an installed plugin cannot import from another. A test in `atomaut` fails when a copy
differs.
