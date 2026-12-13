# atomaut

A Claude Code plugin with the ticket-planning and code-review skills used by the atomaut agent
board, plus a few supporting hooks. The board runs `atomaut:create-ticket` to plan and write tickets
and `atomaut:clean-code-review` to review pull requests. Every skill also works on its own in an
interactive Claude Code session.

## Install

```text
/plugin marketplace add hey-proxie/plugin
/plugin install atomaut@hey-proxie
```

`create-ticket` files tickets in Linear, so it needs a Linear MCP server: the claude.ai Linear
connector (`mcp__claude_ai_Linear__*`) or a Linear server named `linear` (`mcp__linear__*`). The
board also expects the `gh` CLI.

## Skills

A plugin skill's command is its folder name under the plugin's namespace, such as
`/atomaut:create-ticket`. Claude also loads a skill on its own when a request matches its
description.

| Skill | Use when |
| --- | --- |
| [`create-ticket`](skills/create-ticket/) | A piece of work needs filing as a Linear ticket. Grills the work first with `grilling` and `domain-modeling` until every decision is settled, resolves team, project and the Goal label from the live workspace, writes the description in Epic/Story/Task tiers with Given/When/Then acceptance criteria, and attaches the agreed plan. Grilling an existing ticket by key attaches the plan to it. **Unattended** forms serve the board: `unattended: plan <keys> into <dir>` plans existing tickets with no person present, answering its own grill and writing the plan to files, and `unattended` with a description of new work files a new ticket. An unattended run stops only for a question on the escalation list the caller's brief gives, writing a `QUESTION.md`. |
| [`grilling`](skills/grilling/) | A plan, decision or idea needs stress-testing before acting on it. Interviews in rounds, each question with a recommended answer, until no decision is left open. Vendored from [`mattpocock/skills`](https://github.com/mattpocock/skills) under MIT, with its licence alongside it. |
| [`domain-modeling`](skills/domain-modeling/) | Terminology needs pinning down against a repo's glossary, or a decision may earn an ADR. Vendored from [`mattpocock/skills`](https://github.com/mattpocock/skills) under MIT, with its licence alongside it. |
| [`clean-code-review`](skills/clean-code-review/) | A function, class, test, diff or pull request needs a Clean Code review. Reviews against *Clean Code, 2nd Edition*, applying the book's own judgement on when a heuristic does not apply, and cites the principle behind each finding. |
| [`tool-promote-memory`](skills/tool-promote-memory/) | Private Claude memory notes need triage: before opening a PR, before removing a worktree, or on request. Shows one note at a time and routes each to delete, keep private, ticket, plugin PR, repo rule, doc or code comment. Never deletes without confirmation. |
| [`tool-playwright-cli`](skills/tool-playwright-cli/) | You need raw `playwright-cli` commands to drive a browser. Adapted from the skill `@playwright/cli` installs (Apache License 2.0), with rules for a machine shared by several agents. |

## Hooks

| Hook | Event | Blocks? | Does |
| --- | --- | --- | --- |
| `clean-code-context.mjs` | PreToolUse Edit/Write/MultiEdit | no | Loads the Clean Code lens for the file being edited |
| `clean-code-gate.mjs` | Stop | **yes** | Raises Clean Code candidates from the diff and requires a reasoned disposition for each |
| `memory-triage-guard.mjs` | PreToolUse Bash, ExitWorktree | once | Stops `gh pr create` once per repo and branch when memory notes were written on it, and a worktree removal once when the worktree holds untriaged notes, so the author runs `atomaut:tool-promote-memory`. The retry always passes, and `ATOMAUT_SKIP_MEMORY_TRIAGE=1` skips it |

The Clean Code hooks are **opt-in per repo**: they act only in a repo (or a monorepo app folder) that
contains an empty `.claude/clean-code-gate` file, and only on TypeScript under `src/`. See
[`hooks/README.md`](hooks/README.md) for the reasoning behind each hook.

## Tests

The hooks and the skills' load-bearing wording are covered by [bats](https://github.com/bats-core/bats-core)
suites. They need `node`, `jq`, `python3` and `git`:

```bash
bats plugins/atomaut/tests
```
