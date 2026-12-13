---
name: create-ticket
description: Grill a piece of work until every decision is settled, then file it as a well-formed Linear ticket with the agreed plan attached, resolving the team, project and mandatory Goal label from the live workspace, and writing to the team's gold standard (Epic/Story/Task tiers, Given/When/Then acceptance criteria, explicit out-of-scope). Use for "write the Linear ticket for this", "file this as a ticket", "raise a ticket for the work we just scoped", "grill this and raise a ticket", "grill ENG-123 and attach the plan", or as the create step of an audit-repo or scope-then-file workflow. Also runs unattended for a ticket-board worker ("unattended: plan ENG-123 into <dir>"), answering its own grill and writing an existing ticket's plan to files, and, as an unattended create, runs unattended to file a new ticket when the request says "unattended" and describes new work. The grill always runs first. It does NOT implement anything, review a PR, or decide a product direction the person reserved.
allowed-tools:
  - mcp__claude_ai_Linear__save_issue
  - mcp__claude_ai_Linear__list_teams
  - mcp__claude_ai_Linear__get_team
  - mcp__claude_ai_Linear__list_projects
  - mcp__claude_ai_Linear__get_project
  - mcp__claude_ai_Linear__list_issue_labels
  - mcp__claude_ai_Linear__get_issue
  - mcp__claude_ai_Linear__list_issue_statuses
  - mcp__claude_ai_Linear__prepare_attachment_upload
  - mcp__claude_ai_Linear__create_attachment_from_upload
  - mcp__claude_ai_Linear__get_attachment
  - mcp__claude_ai_Linear__delete_attachment
  - mcp__linear__save_issue
  - mcp__linear__list_teams
  - mcp__linear__get_team
  - mcp__linear__list_projects
  - mcp__linear__get_project
  - mcp__linear__list_issue_labels
  - mcp__linear__get_issue
  - mcp__linear__list_issue_statuses
  - mcp__linear__prepare_attachment_upload
  - mcp__linear__create_attachment_from_upload
  - mcp__linear__get_attachment
  - mcp__linear__delete_attachment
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

There is no `create_issue` on either server. `save_issue` both creates and updates, and creates
when `id` is omitted. There is no retry-safe redo: `save_issue` with no `id` always creates. If a
call appears to fail with a timeout or an ambiguous error, check whether it actually succeeded
before retrying, because a retry on top of a silent success mints a duplicate ticket.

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
    nobody. If the brief names no team and `list_teams` does not leave exactly one non-retired team,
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
  - **Step 11** reports every key created, its URL, and the attachments read back from `get_issue`,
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

Call `list_teams`. Match the work to a team from what it returns, and confirm the choice with the
caller before filing, because a ticket on the wrong board is worse than a question. If the caller
named a team, resolve that name with `get_team` rather than assuming its ID.

Discard any team carrying `retiredAt`. Hold the returned `id` and use it for every call from here
on. An ID survives a rename, a name does not. If `save_issue` later rejects the team, re-run
`list_teams` rather than guessing a name variant.

## Step 7: Resolve the project and labels

If the caller asks for the new ticket to be filed like another, as in "file it like ENG-123" or
"copy the labels from ENG-123", read that ticket with `get_issue` and take its project and labels,
except its Goal label, which describes that ticket's work rather than this one. Resolve the
Goal label fresh below either way. This files a new ticket. A ticket named to be grilled is Step
1's existing-ticket path, which files nothing except the children of an epic.

Otherwise call `list_projects` with `team` set to the ID from Step 6 and
`fields: ["id", "name", "summary", "status"]`. The default response is far larger than this needs.

**Discard any project whose `status.type` is `completed` or `canceled` before matching.**
`list_projects` cannot exclude them server-side: `state` takes one value rather than an exclusion
set, and `includeArchived: false` does not cover a project that finished normally. Skipping this
is a real failure mode. Teams keep finished projects in the list, and a completed "Frontend
Platform" project describing the shell, shared components and deployment is a strong false match
for exactly this kind of work.

If no `summary` matches confidently, call `get_project` on the top one or two candidates for the
full `description`. If nothing fits even then, leave the project unset and say so. Do not invent a
project or guess.

Call `list_issue_labels` scoped to the team ID once, with `includeGroups: true`. It covers every
label decision below. The Goal labels are the entries whose `parent` is `Goal`.

**The Goal label is mandatory on every ticket**, whatever its type or priority. Pick exactly one by
the procedure in [`references/goals.md`](references/goals.md), and **confirm the chosen name
appears verbatim in what `list_issue_labels` returned**, under the `Goal` parent, before using it. A
drifted or retired label name fails the whole `save_issue` call, and this is the one label no
ticket may skip, so it is the one worth verifying rather than assuming. If the team has no `Goal`
group at all, skip the label and say so in the report.

Add `ui` for UI work, and any other returned label that clearly applies. Labels in one group are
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

Call `save_issue`, omitting `id`, with the team ID from Step 6, the title from Step 5, the
description from Step 8, the project and full label set from Step 7, and `assignee: "me"` unless
the caller named someone else. `labels` replaces the whole set, so send everything in one call.

For an epic, create the parent first, then each child with `parentId` set to the parent's
identifier, in the order `multi-repo-tickets.md` gives. Use `blockedBy` for a hard dependency
between children and `relatedTo` for a soft one. Never file on another team's board. The
parent's plan attaches to the parent, and each child's plan attaches to that child. The unattended
create form changes this step only as "An unattended create" above lists.

For an existing ticket that Step 4 made an epic, file only the children, with `parentId` set to
that ticket, and leave the ticket's own fields unchanged. The parent's plan still attaches to that
ticket in Step 10, and each child's plan to its child. Start each child from the existing ticket's
team, project and milestone. Still confirm the team as Step 6 says, and resolve each child's own
labels in Step 7, Goal included.

## Step 10: Attach the plan and set the status

Upload each ticket's plan and any ADRs, then set each ticket's status, both as
[`references/plan-attachment.md`](references/plan-attachment.md) describes. The unattended create
form changes this step only as "An unattended create" above lists.

## Step 11: Confirm from the response

Read the created issue back from what `save_issue` returned, or an existing ticket from
`get_issue`. Do not restate what you asked for: a field the server dropped looks identical to one
that stuck unless you check.

Report the key, the URL, the team, the project (or "none matched"), and the label set the response
actually shows, with a one-line reason for the Goal label. Add the attachments `get_issue`
lists and the status the ticket ended in. For an epic, list every child in merge order, so the
reader knows which PR lands first.
