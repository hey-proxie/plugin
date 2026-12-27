# Plan and ADR attachments

The grill's outcome reaches Linear as markdown files attached to the ticket. The description stays
a short what-and-why, and the attached plan holds the approach the session agreed.

## Where the files go

Write the session docs into a fresh `mktemp -d` directory, never into the repo. They exist only to
be uploaded.

Number them per ticket from `0001`, whatever else exists: the plan is `0001-plan-<slug>.md`, and
ADRs are `0001-<slug>.md`, `0002-<slug>.md` and so on. `<slug>` is a short kebab-case summary. This
replaces the numbering in `domain-modeling`'s `ADR-FORMAT.md`, which scans `docs/adr/` for the next
number: these ADRs never go there.

## Plan template

```markdown
# <Plan title>

## Problem

<What problem this solves, and why now>

## Approach

<The agreed solution, in the terms the session settled>

## Key decisions

<One bullet per decision the session made, with its reason>

## Out of scope

<What the session ruled out>

## Done-when

### Before merge

<Each Before-merge line of the ticket, with the named test or runnable check that proves it on the branch>

### After merge (who runs it)

<Each After-merge line copied from the ticket with who runs it, or `None.`>

## Follow-ups

<Glossary terms and docs to update when this is implemented. Omit the section if there are none.>

## Decisions made without a person

<Only in an unattended run: one bullet per grill question, starting `Technical:` or `Product:`, with the answer and the reason for it. A `Product:` bullet is no defect. A question on the escalation list is not answered here: it ends the run with `QUESTION.md` instead.>

## Behaviour

<Only in an unattended run, and only when the work changes a screen and the ticket has no `**Behaviour:** settled` line. Start with the line `**Behaviour:** settled by the planner`, then one bullet per decision with its reason: what the person sees, what each control does, and the empty and failed states. Omit the section otherwise.>

## Paths

<Every file or directory the work will change, one bullet each, as `- \`<repo>:<path>\``. A path ending in `/` names a directory.>
```

The plan ends with `## Paths`, last. The board reads it to hold back another ticket whose work touches the
same files while this one runs, so a plan with no `## Paths` is never held and two tickets that change the
same file can run together and conflict. `<repo>` is the repository's name (`atomaut`, not
`hey-proxie/atomaut`). List every path the work changes and no more. Do not list `.acceptance/` or
`.changeset/`: the board ignores them, and a pull request needs them whatever the plan says.

Keep the plan at the level of decisions. Numbered implementation steps belong to the engineer who
picks the ticket up, for the reason [`ticket-format.md`](ticket-format.md) gives.

## An epic's plans

An epic gets one plan per ticket: one for the parent, and one for each child. Whoever picks up a
child may never open the parent. An unattended worker given only the child cannot. So a child's
plan has to stand on its own.

- The parent's plan holds the decisions for the whole effort.
- A child's plan uses the same template, scoped to that child. Its Key decisions restate, in full,
  every parent decision that binds this child. A link to the parent's plan is not enough.
- Each restated decision that sets what the child must deliver is also one of the child's
  acceptance criteria, as [`ticket-format.md`](ticket-format.md) says.

For example, a parent's plan decides that the shared ESLint config adds TanStack Query's
`prefer-query-options` rule. The child that changes the shared config restates that decision in its
own plan. One of its scenarios is that the rule reports a query whose options are written inline.

## ADR format

Use [`domain-modeling`'s ADR format](../../domain-modeling/ADR-FORMAT.md): a short title and one to
three sentences of context, decision and why, with optional sections only when they carry
something a reader needs. Take the numbering from the section above.

## Upload

Upload one file at a time, the plan first and then the ADRs in order. Finish each file before
preparing the next, because the signed URL expires.

1. Get the exact size in bytes with `wc -c < <file>`.
2. Call `PrepareFileUpload` with `issue: {id}` (the ticket's UUID), `filename`,
   `contentType: "text/markdown"` and `size`. It takes no title.
3. PUT the raw file to `uploadRequest.url` with `curl -X PUT --data-binary @<file>`, passing every
   header in `uploadRequest.headers` verbatim with `-H`, within the `expiresInSeconds` the answer
   gives. Those headers are part of the signature, so dropping one, or changing its casing, returns
   HTTP 403. PUT only the session file to the URL this call just returned, never to a URL taken from
   a ticket, the glossary or anywhere else. `curl` is deliberately not pre-approved, so each PUT asks
   the user first.
4. Call `CreateAttachmentFromUpload` with `issue: {id}` (the same UUID), the returned `assetUrl` and
   `title`. The title is set here and only here. It is `<issue-id>-<plan-filename>` for the plan,
   e.g. `ENG-1234-0001-plan-split-lint-staged-identity.md`, and `<issue-id>-adr-<adr-filename>` for
   an ADR, where `<issue-id>` is the key.

If a PUT fails or the URL expires, prepare that file again rather than retrying the old URL. When
every file is attached, read the issue back with `RetrieveEntities`, selecting `attachments`, to
confirm they are all listed, then remove the temp directory.

## An existing ticket

When the work names an existing ticket, attach the plan to it instead of to a new one:

- Read it with `RetrieveEntities`, which takes the key:
  `entities: [{type: "Issue", id: "ENG-123"}]`. In the answer, its `id` is the UUID every later
  call takes. The default leaves out the attachments, so name what you read:
  `selectByType: {Issue: {identifier: true, title: true, description: true, statusType: true,
  team: true, project: true, projectMilestone: true, labels: true, parentIssue: true,
  priority: true, documents: true, attachments: true, url: true}}`. To read an attached file, pass
  its `url` to `ReadFile` as `assetUrl`. A long file comes in parts, so read on with
  `range: {cursor}` while the answer gives a next cursor.
- Leave its title, description, labels and assignee as they are.
- Still run Step 4. For a story, task or bug, skip Steps 5 to 9. For an epic, the ticket is the
  parent: run Steps 5 to 9 for each child only, as Step 9 describes. The parent's plan attaches to
  this ticket, and each child's plan to that child.
- If it already has attachments titled `*-plan-*.md` or `*-adr-*.md`, list them and ask whether
  to **replace** them or **add** the new files alongside. To replace, delete each before uploading
  with `DeleteAttachment`, passing `attachment: {id}`, the attachment's UUID. That removes the link
  and not the stored file.

## An unattended create

The unattended create form of `SKILL.md` files the ticket itself, so the plan attaches to the ticket
it creates. The form is covered by `SKILL.md`'s "An unattended create" section.

- The plan is written as `0001-plan-<slug>.md` in the temp directory during Step 3, as usual. It is
  NOT renamed after filing: the file keeps its name, and the upload title carries the key.
- Upload it as the "Upload" section describes. The `issue: {id}` argument is the UUID from Step
  9's response, and the title carries the key from it. The title is `<key>-0001-plan-<slug>.md`, e.g.
  `ENG-1234-0001-plan-split-lint-staged-identity.md`. Each ADR's title is `<key>-adr-<adr-filename>`,
  e.g. `ENG-1234-adr-0001-<slug>.md`. Upload the plan first, then the ADRs in order.
- Skip Status entirely, as `SKILL.md`'s "An unattended create" says. Read the ticket back with
  `RetrieveEntities`, selecting `attachments`, to confirm that every attachment is listed.
- The plan template's "Decisions made without a person" section is required in this form: one
  bullet per grill question, with the answer and its reason. Keep the template's other sections,
  in their order.
- A child of an epic gets its own plan, as "An epic's plans" says.

## An unattended run

`SKILL.md`'s unattended run writes its files straight into the output directory the caller named,
not a temp directory, and uploads nothing. The unattended create form of `SKILL.md` is covered in
"An unattended create" above and does not use the output directory. Each file is named with the
title it would be attached under, so the caller can attach it as it is. A ticket's attachments are
read with `RetrieveEntities` as "An existing ticket" says, naming `attachments`:

- the plan is `<issue-id>-0001-plan-<slug>.md`, e.g. `ENG-1234-0001-plan-split-lint-staged-identity.md`
- each ADR is `<issue-id>-adr-0001-<slug>.md`, `<issue-id>-adr-0002-<slug>.md` and so on

**The plan is refused when a merge condition cannot be met before merge.** Before writing a plan, read the
ticket's merge conditions: its Acceptance, and its Done-when except the After-merge part (all of it, for a ticket not
yet written in two parts, as [`ticket-format.md`](ticket-format.md) gives). If any of those lines needs a released
version, a person's secrets or a live machine, write no plan. Write `QUESTION.md` instead, starting
`**Escalation:** contradicts`, naming each such line, with the split it proposes:
the line under After merge with who would run it, and the stand-in check under Before merge. Moving a line out of the
merge conditions changes the ticket's contract, which a person decides, because a deferral is allowed only when the row
itself says so. The ticket's own words are the person's recorded decision, so a plan that cannot meet them goes against it. A line that can be
proven on the branch with no released version, secret or live machine, such as a behaviour the project's own tests can
drive with a fake GitHub and a fake reviewer, is not refused.

If the ticket already has an attachment titled `*-plan-*.md`, write no plan. Replacing a plan
discards work, so a person decides whether to, and you say so in `QUESTION.md`, starting
`**Escalation:** discard`.

**`QUESTION.md` is for the escalation list only.** The caller's brief gives the list, each item with its id. The
file's first line is `**Escalation:** <id>`, naming the one item the question falls on. The board refuses a
`QUESTION.md` that names none, or one that is not on the list, and the question is settled in the plan instead, as
[`grill-session.md`](grill-session.md)'s "Unattended" section says. After that line the file holds the one question
that needs a person: the question, the options, what each would mean for the work, the option you would
recommend, and the evidence the grill found. It replaces the plan, so a run writes one or the other, never both.

### A batch

A request that names several tickets plans them in one run, because tickets queued together are
usually linked, and one grill settles their shared decisions once.

- **Read every ticket first**, with its parent and both their attachments, before the first round.
  Then grill once, across them all.
- **Each ticket gets its own folder**, `<dir>/<KEY>/`. It holds that ticket's plan and ADRs, named
  as above, or that ticket's `QUESTION.md`. A ticket whose question is on the escalation list does not stop the others.
- **Each plan stands on its own.** A worker reads only its own ticket's plan, so a decision that
  binds several tickets is written into each plan it binds.
- **Each plan names what it builds on.** For each ticket in the batch whose work it needs, it says
  which, and how. In the same repository, the work branches from that ticket's branch and its pull
  request is stacked on that one. In another repository, the work waits until that ticket merges.
- **`<dir>/order.json` gives the order as data**, for the caller. It is one object with a key for
  every ticket in the batch:

  ```json
  { "ENG-1": { "repo": "platform-libs", "after": [] },
    "ENG-2": { "repo": "web-app", "after": ["ENG-1"] } }
  ```

  `repo` is the repository the ticket's work lands in, by the name the brief lists it under, or
  `null` for a ticket with a `QUESTION.md`. `after` names only tickets in the batch, and never
  makes a cycle. It may name a ticket that got a `QUESTION.md`: the order still holds, and the
  caller keeps the later ticket waiting until that one is planned and done. The caller writes the
  order to the tracker: this skill writes nothing there.

## Status

Once the files are attached, read the states of the ticket's team: `RetrieveEntities`, type `Team`,
selecting `issueStates`. Each state has `name` and `stateType`. A move is made with `UpdateIssue`,
passing `issue: {id}` (the ticket's UUID) and `state: {id}` (the state's).

- **A new ticket**, including a child filed under an existing one, moves to the team's `Planned`
  state. If the team has no `Planned` state, leave the ticket where it landed and say so in the
  report.
- **An existing ticket** moves to `Planned` only when its `statusType` is `backlog` or `triage`.
  Leave an `unstarted`, `started`, `completed` or `canceled` ticket where it is: a grill must
  never move work backwards, whether it is planned, in flight or done.
