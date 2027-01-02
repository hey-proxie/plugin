# Evidence checklist for one note

Run these checks in order. Run independent checks in parallel. A note is a model-written claim, so each check tries
to prove it wrong.

- **The headline claim.** Find the one sentence the note exists for. Check it against current code with one grep.
  This is the best single check. A note that said "no story has a `play` function" was false: 15 files had one.
- **Counts of the failure.** For a note about a failure mode, count the instances on the default branch now (for
  example the number of files with `data-slot='icon'`). A migration note dies when its migration ends.
- **Tickets.** Read the status, project and date of each ticket the note names. A Done ticket and a merged PR make a
  review record dead.
- **Existing homes.** Grep, in this order: the target repo (`.claude/rules/`, `AGENTS.md`, `internal-docs/`, code
  comments), your team's shared plugin rules, `~/.claude/skills` and `~/.claude/agents`, and `~/.claude/projects/*/memory`.
  A duplicate in your own memory or skills is common.
- **Contradictions.** If the note disagrees with a skill, agent, or another note, find out which is right from the
  live code or config. Two notes once disagreed about CI order, and the live workflow settled it.
- **Agent instructions.** If a note says an agent should not do X, grep `~/.claude/agents` and `~/.claude/skills`
  for the instruction it corrects. Offer to fix the source (see [routes](routes.md)).
- **Claims you plan to keep.** Re-run or re-measure each one: a version, a flag, a command, a count. A negative
  grep is not evidence. Run a positive control, or run the claim itself. Say what you could not re-check.
- **Snapshots.** A note that says `verified <date>`, a baseline, or a layout table is stale by default after a
  month. Re-check its most load-bearing claim.
