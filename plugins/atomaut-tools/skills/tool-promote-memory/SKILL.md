---
name: tool-promote-memory
description: "Triage private Claude memory notes one at a time and promote the ones a team needs into a reviewed repo change. Scans auto memory, personal agent memory, and `.claude/agent-memory-local/` in checkouts, and can limit the scan to notes changed since the current branch was cut. For each note it gathers evidence (stale paths, ticket state, existing rules, contradictions), proposes an outcome with the triage questions, then routes it: delete, keep private, split, Linear ticket, shared-plugin PR, repo rule, repo doc or JSDoc, personal skill or agent edit. Takes the recommended outcome for high-confidence deletes and keeps; asks for everything else. Never bulk-summarises, never deletes without one batch confirmation, never pushes or posts without a yes. Use when the user says 'promote memory', 'triage my memory', 'clean up agent memory', 'what should become a rule', 'sort the old agent-memory notes', or before removing a worktree that holds agent-memory-local notes."
version: 0.1.0
---

# Promote Memory

Moves useful private notes into reviewed team knowledge, one note at a time. Most notes should die instead.

Agent memory is private: repos do not track it. A note reaches the team only when a person promotes it through a
reviewed change. This skill is the route. The notes were model-written and unreviewed, so treat each claim as
unproven. In pilot runs most notes were deletes, and every promoted claim changed during evidence checking.

## Identity

**What this skill does:** Scans private memory stores. Sorts each note with the triage questions. Shows one note at a
time. Routes the user's pick to a real edit, comment, ticket, or PR.

**What it never does:**

- Rewrite or summarise many notes in one pass. A published result (ACE paper, ICLR 2026) saw one rewrite cut notes
  from 18,282 tokens to 122 and accuracy from 66.7% to 57.1%.
- Delete a note on its own. Deletes wait for one batch confirmation, by exact path (Step 5).
- Commit on a default branch, push, open a PR, or post to Linear without a yes for that action.
- Promote a claim it has not checked against the current code.

## Step 0: Choose the scope

Ask the user which store to work on, unless the request already says. Default to the smallest one. When a PR step
calls this skill, skip the question (see "When a PR step calls this skill").

| Store | Where | Scan flag |
| -- | -- | -- |
| Auto memory | `~/.claude/projects/<project>/memory/`, one folder per launch folder | `--scope auto` (all of them), narrowed with `--project` |
| Personal agent memory | `~/.claude/agent-memory/<agent>/` | `--scope agent` |
| Checkout-local agent memory | `<repo>/.claude/agent-memory-local/<agent>/`, and the same folder under the folder the session started in | `--scope local` |
| Project-scope agent memory | `<repo>/.claude/agent-memory/<agent>/`. Repos no longer track it, so old copies show up here. | `--scope tracked` |
| Any other folder | for example `<workspace>/.claude/agent-memory-local` | `--dir PATH` |

An agent started in a folder that is not a git repo, such as a workspace root, writes its memory under that folder.
Run the scan from that folder, or pass it with `--dir`.

The target repo is the repo whose PR will carry repo rules and docs. A run can touch several repos. Make a scratch
worktree for each (see [mechanics](references/mechanics.md)). Never commit on the default branch.

## Step 1: Scan

```bash
python3 -I "${CLAUDE_PLUGIN_ROOT}/skills/tool-promote-memory/scripts/scan_notes.py" \
  --repo <target-repo> --repos-root <folder that holds your checkouts> --scope <scope> \
  [--project=<text in the auto-memory folder name>] [--dir PATH] \
  [--since-branch | --since YYYY-MM-DD] > <scratchpad>/promote-scan.json
```

The script reads only. It needs git and Python 3.9 or newer. The top of the script lists every flag, the output and
the exit codes. It exits with a message on stderr when the target repo cannot be read. It lists any other repo it
could not read in `repos_failed`.

Each note record has `path`, `scope`, `folder`, `name`, `type`, `description`, `bytes`, `age_days`, `modified`,
`modified_source`, `session`, `promoted`, `triaged`, `tickets`, `wikilinks`, `wikilinks_unresolved`,
`same_name_elsewhere`, `paths_missing`, `paths_moved`. It skips `MEMORY.md` indexes and `type: user` notes. It also
skips notes that carry `promoted:` or `triaged:`, because a person already decided about them. `skipped_marked`
counts them. Pass `--include-marked` to see them again.

Save the JSON. Report the count by folder and type in two lines. Keep a decisions file (`promote-decisions.tsv`:
outcome, note, reason) and a learnings log in the scratchpad as you go.

Read the evidence fields as hints:

- `modified` is the later of the note's `modified:` frontmatter and its file time. Claude Code writes `modified:`
  when its Write and Edit tools save a note, so an edit made another way can leave it stale. `modified_source` says
  which one won. A copied file shows the copy time.
- `session` is the session that first saved the note. Notes from one session share it.
- `paths_missing` means no scanned repo tracks that path. Every false hit deserves a look: check by hand.
- `same_name_elsewhere` is a note with the same name in your memory, ignoring a `feedback-` or `reference-` prefix.
  Compare it. It is usually a duplicate.
- `wikilinks_unresolved` lists `[[links]]` that point at nothing.

**Use the `path` field to open a note. File names differ from the `name` field.** Never rebuild a path from a name.

## When a PR step calls this skill

The `memory-triage-guard` hook calls this skill. It stops `gh pr create` once per repo and branch when untriaged
notes look like the branch's work, and its message gives the scan to run. Any other PR step can call the skill the
same way. The point is to triage while the author still remembers why a note matters. In PR mode, do these in place
of Steps 0 and 1, and then go on with Steps 2 to 5.

### The scan

1. **Skip Step 0, and run the scan the hook's message gives.** By hand, run it from the folder the session started
   in, so its checkout-local store is read: `--scope all --since-branch --repo <repo of the PR>`, plus
   `--project=<name of this session's auto-memory folder>`. The name is the name of the folder above `memory/`. It
   starts with a dash, such as `-Users-me-work`, so write it with `=`. The match is "contains", so it also picks up
   folders for repos inside the launch folder, sibling folders whose name starts the same way, and scratchpad folders.
   Keep the notes whose `scope` is exactly `auto:<name>`, and drop `agent-personal:` notes. Without `--project` the
   scan reads every project folder on the machine.
2. **Say which cut date it used.** Read `since` and `since_source` in the output. A branch checked out from its own
   remote has no usable creation date, so the oldest author date on the branch is used. If neither exists, the scan
   exits and asks for `--since`.
3. **Expect many notes from other work.** The auto-memory folder is shared by every repo and branch of a workspace.
   The hook stopped the PR because some notes look like this branch's work: this session saved them, they sit in the
   repo's own memory, or their text names the branch or its ticket. Show those first. The rest changed since the
   branch started but may belong to other work, so the author picks **Skip** for them. Skip leaves a note unmarked
   (Step 5), so the branch that wrote it still finds it.
4. **Scope limits.** Project-scope notes (`--scope tracked`) have no `modified:`, so they show their checkout time and
   always pass the date filter.

### While you decide (Step 3)

1. **Ask about at most five notes.** A note taken without asking, a high-confidence delete or keep, does not count.
   Ask about the notes that look like the branch's work first, newest first. Leave the rest unmarked, so the next PR
   finds them, and say how many are left.
2. **Offer a few older notes, if slots are left.** When fewer than five questions went to the branch's notes, run the
   same scan again without `--since-branch`. Drop the notes the first scan listed, sort the rest by `modified`, oldest
   first, and offer the oldest ones, up to three and up to the slots left under the cap. Notes that carry `promoted:` or
   `triaged:` are already skipped. One "no" ends the offer for this PR. A delete still waits for the one batch
   confirmation in Step 5. This works the old pile down a little with every PR, and never asks for a clean-up session.

### Around the skill

1. **Do not run this skill inside a subagent.** A subagent cannot ask the person. If the hook stopped a subagent, it
   reports back to its caller, and the caller runs this skill.
2. **When triage ends, go back to the step that opened the PR.** Run the command again, unchanged. The guard passes it.

## Before a worktree is removed

The same hook stops `git worktree remove` and `ExitWorktree` with `remove` once per worktree. Subagent local memory
is written under the folder the session started in. If that folder is a worktree, removing the worktree deletes the
notes. In a test, a `memory: local` note landed in the folder the session started in, inside the worktree, and went
with it. The Claude Code docs do not say where local memory goes for a worktree or a folder outside a repo, so check
the folder instead of assuming.

Run the scan from the worktree: `--repo <worktree> --scope local --include-marked --include-user`. This is not PR
mode: the cap of five and the drip do not apply, because every note that is not promoted goes with the worktree.
Marked notes and `type: user` notes are included on purpose. A note kept private does not survive, because it stays
in the worktree. For each note, promote it, or move it out of the worktree, for example into
`~/.claude/agent-memory/<agent>/`, or let it go. Then run the removal again.

## Step 2: Sort each note

For each note:

1. **Read the whole note.**
2. **Gather evidence.** Follow the [evidence checklist](references/evidence.md). Start with the one sentence the note
   exists for, and check it against current code with one grep.
3. **Ask whether the note is an agent's working memory.** A note in `agent-memory-local/<agent>/` is what that agent
   reads next session. Would the agent do worse without it? A personal procedure defaults to **Keep private**.
   Review records, finished-migration notes and stale baselines default to **Delete**.
4. **Sort with the triage questions.** The first yes decides.

| # | Question | Outcome |
| -- | -- | -- |
| 0 | Can lint, a hook, or a test enforce this? | **Enforce.** Delete the note. |
| 1 | Is it only about how I work? | **Keep private.** |
| 2 | Is it finished, stale, or already stated in a rule, doc, skill, or code comment? | **Delete.** |
| 3 | Does it record an unfixed defect, or belong to one open, related ticket? | **Ticket.** |
| 4 | Does every repo of its kind need it? | **Shared plugin.** |
| 5 | Does an agent need it while it edits certain files in this repo? | **Repo rule** with `paths:`. |
| 6 | Is it history, reasoning, or a consumer-facing trap that people read? | **Repo doc**, or **JSDoc** on the owning component. |

A note can hold two topics: one worth promoting and the rest dead. Use **Split**: promote the one topic, and put the
note on the delete list.

After the sort, **set a confidence**:

- **High:** two independent sources agree. For a delete, that is for example a Done ticket plus code or docs that
  already hold the fact, or the headline claim is false. For Keep private, it is a plain personal procedure.
- **Medium:** anything that would write outside the private store, anything where one claim is unchecked, or any
  call a person might reasonably reverse.
- **Low:** do not guess. Ask.

## Step 3: Decide with the user

**High-confidence Delete or Keep private: take the recommended outcome without asking.** Show a compact block: the
note name, the proof in two or three lines, and the outcome. Record it in the decisions file. A delete only goes on
the to-delete list. Nothing is removed yet.

**Everything else: ask.** Use AskUserQuestion. Put the proposed outcome first, marked Recommended, then Delete, Keep
private and Skip. The user can type another route. When two notes are ready at the same time, ask both questions in
one call. Show the note first: quote the key lines, say how many you cut, give the proposal, the question that
decided it, the confidence and the evidence. Include `feedback` notes: many are team conventions in disguise.

When a user overrides a recommendation, they usually choose a more durable route: a ticket instead of a fix PR, or a
JSDoc line instead of Delete. Prefer the durable route when a defect or a consumer-facing trap is real.

## Step 4: Route the pick

Show the exact text or diff first. Then do it. Local edits and local commits in a scratch worktree need no extra yes
once the user chose that route. A push, a PR or a Linear post always needs its own yes. The
[routes](references/routes.md) say how to do each one: repo rule, repo doc or JSDoc, personal skill or agent edit,
ticket, shared plugin, enforce, fix the source.

## Step 5: Close out

1. **End every note you showed in one of three states.** Use the Edit tool, and open the note by its scan `path`.
   Add the marker under `metadata:` (add the block if the note has none).
   - **Deleted.** It is on the delete list and goes after the confirmation in item 3. It needs no marker.
   - **Marked.** `promoted: <date> <route> <where>` after a promotion. `triaged: <date>` after Keep private, or when
     a note comes off the delete list. A Keep private that you took without asking gets `triaged: <date> auto`, and
     you list it in the summary so the user can reverse it. Never delete a promoted note on your own.
   - **Skipped.** The user chose Skip, or the note belongs to another branch. Leave it unmarked, so a later scan
     shows it again.
2. **Show the to-delete list** as a table (path or name, one-line reason). Name the three weakest calls aloud. Ask
   once. Also ask about any old duplicate store. Offer a reversible `mv` to the scratchpad, not a delete.
3. **On a yes:** copy the whole store to the scratchpad first. Delete each file by its exact path. Refuse any path
   outside the store. Never use a glob or `rm -rf`. Then remove the deleted notes' lines from every `MEMORY.md` index
   in that store, and rebuild an index that was incomplete. Check that every remaining link resolves.
4. **Print a summary:** counts per outcome, the commits and branches (not pushed), the tickets filed, the files
   changed outside the repos, the notes kept private (and which of them were marked `auto`), the notes skipped, and
   the open actions (pushes, PRs, posts).

## Guardrails

- A model sort is a draft. A pilot sort of 36 tracked notes gave 83% deletes. Every outcome still needs evidence.
- Do not invent facts. Every sentence in a promoted rule comes from the note or from a check you ran.
- Agent notes can hold secrets or customer data. Do not promote a token, a credential, or a customer name. Flag it
  and propose Delete.
- If a store is empty, say so and stop.
