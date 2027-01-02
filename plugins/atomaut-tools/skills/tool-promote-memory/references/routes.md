# Routes for a picked outcome

Show the exact text or diff first, then do it. A push, a PR or a Linear post needs its own yes.

**Delete / Keep private.** No repo change. See Step 5 in `SKILL.md`.

## Repo rule (`.claude/rules/<name>.md`)

- Frontmatter has `paths:` with globs. A rule without `paths:` loads in every session.
- Match the style of a neighbouring rule. Read one first.
- Keep the **why**. Cut only what the evidence shows is stale.
- Append at the end of an existing file, after its last paragraph. Do not insert above a closing paragraph.
- End with `Source: agent-memory note <name>, checked <date>.` Then say what you re-measured and what you did not.
  **A Source line may claim only checks you ran.**
- One topic per rule. One commit per item.

## Repo doc or JSDoc

Same rules. For a consumer-facing trap (a testing quirk, a props pitfall), the owning component's JSDoc is the best
home, because consumers read it. Put the new text where the related text already is.

## Personal skill or agent edit

For a procedure that only the user's own tools need, add it to the right file under `~/.claude/skills` or
`~/.claude/agents`, or a `references/` file the skill links. Back up the original first. Mark any claim you could not
re-test.

## Ticket

- For a recorded defect: reproduce it on the default branch first and put the repro in the ticket.
- File it with the sibling [`create-ticket`](../../create-ticket/SKILL.md) skill, which applies the team and label
  rules. It grills the work first, so it interrupts the one-note-at-a-time flow. Hold the ticket picks, and file them
  together after the last note.
- For an existing ticket: it must be **open** and **related to the work the note covers**. A closed or unrelated
  ticket reaches nobody (a pilot sort once routed a note to a ticket that had closed three weeks earlier in an
  unrelated project). Propose Delete instead.
- Show the text. Post it after a yes. Read it back.

## Shared plugin

Destination: the shared plugin your team uses that matches the theme. Work in a scratch worktree. A plugin
cannot load a rule by itself: something must copy rules into repos. Keep `paths:`. A
promoted entry that must act at edit time needs a hook change. Say so in the PR. Use stable GitHub URLs, not
relative links that leave the plugin. Save the note text to the scratchpad first.

## Enforce

Search for an existing lint rule. If one exists, delete the note. If none exists, add a comment on the repo's
lint-rule ticket, if there is one. Open a new ticket only if serious.

## Fix the source

If the evidence showed that an agent or skill still does the wrong thing, fix it. Back up the file to the
scratchpad first. Change only the lines at fault. List other files with the same fault, and do not change them
without a yes.
