---
name: create-ticket
description: Grill a piece of work until every decision is settled, then file it as a well-formed Linear ticket with the agreed plan attached, resolving the team, project and mandatory Goal label from the live workspace, and writing to the team's gold standard (Epic/Story/Task tiers, Given/When/Then acceptance criteria, explicit out-of-scope). Use for "write the Linear ticket for this", "file this as a ticket", "raise a ticket for the work we just scoped", "grill this and raise a ticket", "grill ENG-123 and attach the plan", or as the create step of an audit-repo or scope-then-file workflow. Also runs unattended for a ticket-board worker ("unattended: plan ENG-123 into <dir>"), answering its own grill and writing an existing ticket's plan to files, and, as an unattended create, runs unattended to file a new ticket when the request says "unattended" and describes new work. The grill always runs first. It does NOT implement anything, review a PR, or decide a product direction the person reserved.
allowed-tools:
  - mcp__claude_ai_Linear__RetrieveEntities
  - mcp__claude_ai_Linear__DescribeEntityTypes
  - mcp__claude_ai_Linear__CreateIssue
  - mcp__claude_ai_Linear__UpdateIssue
  - mcp__claude_ai_Linear__ListTeams
  - mcp__claude_ai_Linear__ListProjects
  - mcp__claude_ai_Linear__ListIssueLabels
  - mcp__claude_ai_Linear__GetCurrentUser
  - mcp__claude_ai_Linear__ListUsers
  - mcp__claude_ai_Linear__PrepareFileUpload
  - mcp__claude_ai_Linear__CreateAttachmentFromUpload
  - mcp__claude_ai_Linear__ReadFile
  - mcp__claude_ai_Linear__DeleteAttachment
  - mcp__linear__RetrieveEntities
  - mcp__linear__DescribeEntityTypes
  - mcp__linear__CreateIssue
  - mcp__linear__UpdateIssue
  - mcp__linear__ListTeams
  - mcp__linear__ListProjects
  - mcp__linear__ListIssueLabels
  - mcp__linear__GetCurrentUser
  - mcp__linear__ListUsers
  - mcp__linear__PrepareFileUpload
  - mcp__linear__CreateAttachmentFromUpload
  - mcp__linear__ReadFile
  - mcp__linear__DeleteAttachment
  - Skill
  - Agent
  - Read
  - Write
  - Glob
  - Grep
  - Bash(mktemp:*)
  - Bash(wc -c:*)
---

# Create a Linear ticket

Grill the work until every decision is settled, then turn it into a real, well-formed Linear
ticket with the agreed plan attached. The grill is mandatory: a vague brief otherwise becomes a
vague ticket. Write a ticket a person would be proud of, and file it correctly.

## Linear MCP

`mcp__claude_ai_Linear__*` is the person's claude.ai Linear connector. `mcp__linear__*` is the Linear
server on the instance's own key, which the atomaut board's writer uses. The skill uses
whichever the session has. If neither is available, stop and say so, and never invent a ticket ID.
The interactive form may instead draft the ticket for a person to file.

`CreateIssue` creates a ticket and `UpdateIssue` changes one. There is no retry-safe redo:
`CreateIssue` always creates. If a call appears to fail with a timeout or an ambiguous error, check
whether it actually succeeded before retrying, because a retry on top of a silent success mints a
duplicate ticket.

Inputs take UUIDs, while people use keys such as `ENG-123`. Before a call that needs a ticket's
UUID, read it from the key with `RetrieveEntities`. `CreateIssue` returns both, so a new ticket
needs no lookup. Titles, file names and the report use the key.

`RetrieveEntities` returns summary fields unless `selectByType` names others, and a selection
replaces that default, so a call names every field it reads. `DescribeEntityTypes` lists the field
names. An entity it cannot find is left out of the answer with no error.

## Teams: resolve, never hardcode

This file carries no team ID and no team name string. Step 6 resolves the team from the live
workspace, because a hardcoded name goes wrong on a typo or a rename, and a hardcoded list of
teams goes wrong when one is added.

## Supporting files

Read these fresh at the step that needs them, rather than from a prior run's memory.

| File | Read it at | Covers |
| --- | --- | --- |
| [`references/grill-session.md`](references/grill-session.md) | Step 2, always | How the grill adapts to a ticket: no repo writes, both glossary names, ADRs, when it is done |
| [`references/plan-attachment.md`](references/plan-attachment.md) | Steps 3 and 10, always | Plan and ADR formats, the upload sequence, an existing ticket, status |
| [`references/ticket-format.md`](references/ticket-format.md) | Step 8, always | Tiers, acceptance criteria, voice, ADRs |
| [`references/gherkin-guidelines.md`](references/gherkin-guidelines.md) | Step 8, for a story | The full Given/When/Then specification |
| [`references/multi-repo-tickets.md`](references/multi-repo-tickets.md) | Step 8, for an epic or multi-repo work | Dependency order, cross-team rules, Linear hygiene |
| [`references/goals.md`](references/goals.md) | Step 7, always | How to pick the Goal label. The list of Goal labels is read from Linear, not kept here |

## An unattended run

A caller with no person to answer, such as a ticket-board worker, runs this skill unattended. This
section covers the form that plans existing tickets. A run takes that form when the request says
"unattended" and names one or more existing tickets and an output directory, as in "unattended:
plan ENG-123 into /tmp/plan-out". The other form, which files a new ticket, is "An unattended
create" below. In the form that plans existing tickets:

- **It plans each named ticket and writes nothing to Linear.** It files no ticket or child, uploads
  nothing and changes no status. Steps 1 to 4 run as written. Steps 5 to 9 and 11 do not run.
- **The grill answers itself.** Step 2 follows the "Unattended" section of
  [`references/grill-session.md`](references/grill-session.md), and nobody confirms the result. Every
  question that is not on the escalation list is settled in the plan, taking the option you would
  have recommended, and recorded under "Decisions made without a person".
- **The plan goes to files.** Step 3 writes the plan and any ADRs into the output directory, named
  as the "An unattended run" section of
  [`references/plan-attachment.md`](references/plan-attachment.md) says, and shows them to nobody.
  That replaces Step 10: the caller attaches them and sets the status.
- **It files no children.** A ticket whose work spans more than one repo gets one plan that names
  each repo's part.
- **A question on the escalation list ends the run** with `QUESTION.md` in the output directory
  and no plan. The caller's brief gives the list, each item with an id, and the file starts with
  `**Escalation:** <id>`. Any other question is not one only a person can answer: settle it in the
  plan. The board refuses a `QUESTION.md` for it.
- **Several tickets are planned as one batch**, as in "unattended: plan ENG-1, ENG-2 into /tmp/plan-out":
  one grill, a folder per ticket and an `order.json`, as `plan-attachment.md`'s "A batch" says.

### An unattended create

A request that says "unattended", describes new work, and names no existing ticket and no output
directory runs the full skill and files the ticket itself, with nobody to answer. Example:
"unattended: file a ticket for the settings page losing its scroll position after a save". The
caller reads the outcome from this run's report, not from Linear, so the report must name the keys
in plain text.

- **Steps 1 to 11 run**, with ONLY these differences:
  - **Step 2** follows the "Unattended" section of
    [`references/grill-session.md`](references/grill-session.md): a self-grill, with every answer
    recorded with its reason. Nobody confirms.
  - **Step 3** writes the plan, and any ADRs, to the temp directory as usual, but shows them to
    nobody. The plan has a "Decisions made without a person" section: one bullet per grill question,
    with the answer and its reason.
  - **Step 6** takes the team from the caller's brief: a named team, else the parent's team. It asks
    nobody. If the brief names no team and `ListTeams` does not leave exactly one non-retired team,
    the run ends before Step 9 with a needs-human outcome saying so. Nothing is filed. A named team
    that does not resolve ends the run the same way.
  - **Steps 7 and 8** run as written, with the form's choices (project, goal, priority, parent) as
    given requirements the caller has already fixed. Do not ask about them.
  - **Steps 9 and 10** file and attach for real. An epic is allowed, as Step 9 describes: the parent
    first, then each child.
  - **No status move.** The Planned move in Step 10 and the Status section of
    [`references/plan-attachment.md`](references/plan-attachment.md) are skipped, because the caller
    may create tickets but never update one. The ticket stays in the state it lands in.
  - **A question on the escalation list ends the run before Step 9.** Nothing is filed, and the
    run's report names the item by its id, the question and the evidence. The caller turns that
    into its needs-human outcome. Any other question is settled by the grill, as above. A brief
    too thin to name any work to grill is a failure, not an item of the list: the report says what
    the brief lacks and nothing is filed, so Step 1's request for more detail takes this route.
  - **Step 11** reports every key created, its URL, and the attachments read back with `RetrieveEntities`,
    so the caller can write the keys into its outcome.

## Step 1: Get the work, and spot an existing ticket

If the brief does not already say, ask what the work is and what problem it solves. Ask once for a
Figma or reference link if the work is visual.

If the request names an existing ticket to grill, as in "grill ENG-123" or "attach the plan to
ENG-123", the plan attaches to that ticket rather than to a new one. If the work spans more than
one repo, that ticket becomes the parent, and Step 9 files one child per repo under it. Follow the
existing-ticket section of [`references/plan-attachment.md`](references/plan-attachment.md) after
Step 3. A ticket named only as a model for a new one is Step 7's case instead. If it is unclear
which the caller means, ask before grilling.

## Step 2: Grill

Invoke the `atomaut:domain-modeling` and `atomaut:grilling` skills with the Skill tool, and run the
grill using domain modelling, with the brief as its starting point. Follow
[`references/grill-session.md`](references/grill-session.md) throughout: where it conflicts with
either skill, it wins. Do not skip this step, and do not continue until the user confirms a shared
understanding.

The grill settles every decision. No line of the ticket's Acceptance, Done-when or Open-check may
leave one open: no "decide whether", "choose between" or "TBD". A worker follows the plan and has
nobody to ask, so an open line reaches it as a guess. Write the answers into the ticket. In an
unattended run the planner settles them, taking the option it would have recommended.
Work that changes a screen also gets a behaviour pass: what the person sees, what each control does,
and what the empty and failed states show. Its outcome is written into the ticket too, as
[`references/grill-session.md`](references/grill-session.md) and
[`references/ticket-format.md`](references/ticket-format.md) say.

## Step 3: Write the plan

Write the plan, and an ADR for each decision that earned one, to a temp directory in the formats
[`references/plan-attachment.md`](references/plan-attachment.md) gives. An epic gets a plan for the
parent and one for each child, as that file's "An epic's plans" section says. Show them to the user
and take their corrections before anything is filed.

## Step 4: Pick the tier

The tier decides how much Step 8 writes and which references it reads.

- **Epic** — a phase of work, or an effort spanning more than one repo. A parent plus one child
  per repo.
- **Story** — one releasable slice. The common case. One ticket.
- **Task or bug** — terse. One ticket, a short checklist, a pointer.

If the description names more than one repo or package, it is an epic. Say which tier you picked
and why, in one line.

This step runs for an existing ticket too. Step 9 says what an epic means there.

## Step 5: Title

`<type>(<scope>): <concise description>`, where `<type>` is a Conventional Commits type
(`feat`, `fix`, `refactor`, `chore`, `test`, `docs`) and `<scope>` is the package the work lands
in. Use the repo name for a single-app repo (`web-app`) and the package for a monorepo
(`ui-shell`, `ui-settings`, `shared-utils`, `shared-react-utils`). Naming the package keeps the
title useful once the description fills in.

This is a recommended convention, not one already universal in this team's ticket history. Do not
present it as established house style if the caller pushes back.

Examples:

- `fix(web-app): pagination resets to page 1 after a filter change`
- `feat(ui-settings): add a per-org API token rotation control`
- `refactor(shared-react-utils): collapse the two pagination hooks`

## Step 6: Resolve the team

Call `ListTeams`. It leaves retired teams out unless `includeRetired` is set, so leave that unset,
and never use a team whose `retired` is true. It returns 25 teams by default and 50 at most: read
further pages with `skip` while `page.hasMore` is true. Match the work to a team from what it
returns, and confirm the choice with the caller before filing, because a ticket on the wrong board
is worse than a question. If the caller named a team, pass the name or key as `query` rather than
assuming its ID. `query` matches a substring, so check that the returned name or key is the one
asked for.

Hold the returned `id` and use it for every call from here on. An ID survives a rename, a name does
not. If `CreateIssue` later rejects the team, re-run `ListTeams` rather than guessing a name
variant.

## Step 7: Resolve the project and labels

If the caller asks for the new ticket to be filed like another, as in "file it like ENG-123" or
"copy the labels from ENG-123", read that ticket with `RetrieveEntities`, selecting `project` and
`labels`, and take its project and labels, except its Goal label, which describes that ticket's
work rather than this one. Resolve the Goal label fresh below either way. This files a new ticket.
A ticket named to be grilled is Step 1's existing-ticket path, which files nothing except the
children of an epic.

Otherwise call `ListProjects` with `view: {type: "Team", teamId: <team UUID>}` (the ID from Step 6),
`filter: {"statusType": {"$not": ["completed", "canceled"]}}`,
`select: {name: true, description: true, status: true}` and `limit: 50`, and read further pages with
`skip` while `page.hasMore` is true.

**Keep that filter.** Teams keep finished projects in the list, and a completed "Frontend Platform"
project describing the shell, shared components and deployment is a strong false match for exactly
this kind of work.

If no `description` matches confidently, call `RetrieveEntities` on the top one or two candidates,
type `Project`, selecting `content`, the full text. If nothing fits even then, leave the project
unset and say so. Do not invent a project or guess.

Call `ListIssueLabels` with `view: {type: "Team", team: {id: <team UUID>}}`, `includeGroups: true`,
`select: {name: true, description: true, group: true, isGroup: true}` and `limit: 50`. Read further pages with
`skip` while `page.hasMore` is true, and read every page before you say a label is missing: a label
on a later page would look like a retired one. The answer covers every label decision below. The
Goal labels are the entries whose `group` is `Goal`. `group` is returned only because `select`
names it.

**The Goal label is mandatory on every ticket**, whatever its type or priority. Pick exactly one by
the procedure in [`references/goals.md`](references/goals.md), and **confirm the chosen name
appears verbatim in what `ListIssueLabels` returned**, in the `Goal` group, before using it. A
drifted or retired label fails the whole `CreateIssue` call, and this is the one label no ticket may
skip, so it is the one worth verifying rather than assuming. If the team has no `Goal` group at all,
skip the label and say so in the report.

Add `ui` for UI work, and any other returned label that clearly applies. Never apply an entry whose
`isGroup` is true: it is the group itself, not a label. Labels in one group are
mutually exclusive: two children of one group fail the create with "Only one label in a group can
be applied to an issue."

## Step 8: Write the description

Read [`references/ticket-format.md`](references/ticket-format.md) and write to the tier from Step 4. Also read
[`references/gherkin-guidelines.md`](references/gherkin-guidelines.md) for a story's acceptance criteria, and
[`references/multi-repo-tickets.md`](references/multi-repo-tickets.md) for an epic's child ordering and cross-team rules.

Ground the pointers in the repo rather than in guesswork. Grep or Glob for the files the work
touches, and cite real paths.

Keep it tight. The ticket says what and why, and ends by pointing to the attached plan for the
agreed approach. Do not paste the plan into the description, and do not paste code.

Every decision that binds a ticket becomes one of its acceptance criteria. For an epic's child,
that includes each decision in the parent's plan that binds the child, as `ticket-format.md` says.

## Step 9: File it

Call `CreateIssue` with `team: {id}` (the ID from Step 6), the title from Step 5, the description
from Step 8, `project: {id}` and the full label set from Step 7 as `labels: [{id}]`, and
`assignee: {id}`. Each `{id}` is a UUID. Send everything in one call.

The assignee is the person running the skill, unless the caller named someone else.

- **Yourself:** `GetCurrentUser` gives the UUID. If that call is refused or fails, as a board's host
  may refuse it, file the ticket with no assignee, and the report says so.
- **Someone else:** find their UUID from what the caller gave.
  1. **A profile URL**, `https://linear.app/<workspace>/profiles/<display name>`:
     `RetrieveEntities`, type `User`, takes it, but not a bare name. `<workspace>` is the part after
     `linear.app/` in any ticket's URL.
  2. **A name or an email:** `ListUsers` with `query` set to it and
     `select: {name: true, displayName: true, email: true}`. Read further pages with `skip` while
     `page.hasMore` is true, and read every page before you count the matches. `query` also matches
     part of a word, so a user it returns is not yet a match:
     - An email matches the user whose `email` is the same, ignoring case.
     - A name matches a user when every word of it is a whole word of their `name`, or it is their
       whole `displayName`, ignoring case and accents.
  3. **A single word with no `@`** may also be a display name, so try the profile URL built from it
     too, as in 1, whatever `ListUsers` found. `ListUsers` does not promise to search display names,
     so the user the URL returns is a match beside any from 2.
  4. **Exactly one person matches:** use that user's `id`. The same user found both ways is one person.
  5. **None, more than one, or a refused or failed call:** ask the caller, showing the names of the
     people it could be. With nobody to ask, file the ticket with no assignee. The report says so and
     why, and gives those names, never their emails. One exception: when `ListUsers` is refused or
     fails and the profile URL returns a user, use that user.

For an epic, create the parent first, then each child with `parent: {id}` set to the parent's UUID,
in the order `multi-repo-tickets.md` gives. Put relations in `relationships`, a list:
`{isBlockedBy: <uuid>}` for a hard dependency and `{isRelatedTo: <uuid>}` for a soft one. Never file
on another team's board. The parent's plan attaches to the parent, and each child's plan attaches to
that child. The unattended create form changes this step only as "An unattended create" above lists.

For an existing ticket that Step 4 made an epic, file only the children, with `parent: {id}` set to
that ticket's UUID, and leave the ticket's own fields unchanged. The parent's plan still attaches to
that ticket in Step 10, and each child's plan to its child. Start each child from the existing
ticket's team, project and milestone (`milestone: {id}`, from its `projectMilestone`). Still confirm
the team as Step 6 says, and resolve each child's own labels in Step 7, Goal included.

## Step 10: Attach the plan and set the status

Upload each ticket's plan and any ADRs, then set each ticket's status, both as
[`references/plan-attachment.md`](references/plan-attachment.md) describes. The unattended create
form changes this step only as "An unattended create" above lists.

## Step 11: Confirm from the response

Read each ticket back with `RetrieveEntities`, naming in `selectByType` its identifier, title,
team, project, projectMilestone, parentIssue, relations, priority, labels, status, assignee,
attachments and url. Do not restate what you asked for: a
field the server dropped looks identical to one that stuck unless you check.

Report the key, the URL, the team, the project (or "none matched"), and the label set the response
actually shows, with a one-line reason for the Goal label. Add the assignee (or that there is none,
and why), the attachments it lists and the status the ticket ended in. For an epic, list every child
in merge order, so the reader knows which PR lands first.
