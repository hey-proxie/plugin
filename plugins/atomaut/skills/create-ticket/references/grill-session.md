# Grill session rules

`create-ticket` runs the [`grilling`](../../grilling/SKILL.md) skill with the
[`domain-modeling`](../../domain-modeling/SKILL.md) skill before it writes anything. These rules
adapt that session to a ticket. Where they conflict with either skill, these rules win.

## Start from the brief

Give `grilling` the caller's description as its starting point. A thorough brief, such as one
from an upstream scoping or audit step, settles most of the design tree before the first round, so
the session can be a single round. It still runs. What matters is that the user confirms the shared
understanding, not how many questions it takes.

Which team, project and labels the ticket gets are not grill questions. Steps 6 and 7 resolve them
from the live workspace. The tier is not normally a question either, because Step 4 picks it from
what the grill settled. Ask it only when the grill leaves it genuinely open, for example whether
the work is one releasable slice or one per repo, with your recommended answer.

## The glossary is read, never written

`domain-modeling` reads the repo's glossary, `GLOSSARY.md` or a `GLOSSARY-MAP.md` pointing to
several. A repo that predates that name keeps it in `CONTEXT.md` or `CONTEXT-MAP.md` instead, so
read whichever exists. Challenge terms, sharpen vague language,
test boundaries with scenarios and check against the code, exactly as `domain-modeling` describes.

**Do not write anything to the repo during the session.** That overrides `domain-modeling`'s
instructions to update the glossary inline and to create `docs/adr/`. No glossary, ADR, agent
memory or other file changes, not even a small forward-looking note. A term the session resolves,
or a doc that will need updating, goes in the plan's Follow-ups section, and the edit happens when
someone implements the ticket.

**Why:** until the ticket is implemented, the attached plan is the only place a new decision lives.
A file edited during planning runs ahead of the feature it describes.

## Every decision is settled

The grill settles every decision the ticket rests on before anything is written. No line of the
ticket's Acceptance, Done-when or Open-check may leave one open: a line that says "decide whether",
"choose between" or "TBD" is a decision the grill did not finish. A decision left open reaches the
worker as a guess, because the worker follows the plan and has nobody to ask. When a person
answers the grill, their answers are written into the ticket. When nobody does, the planner settles
each one itself, as "Unattended" below says.

A screen's behaviour is grilled too, for work that changes a screen. The pass covers what the person
sees, what each control does, and the empty and failed states. Its answers are written into the
ticket, with the `**Behaviour:** settled` line that ticket-format.md describes. A planner that
settles the behaviour itself writes `**Behaviour:** settled by the planner` in the plan instead.

Once the answers are written in, the ticket carries `**Decisions:** settled`, which settles its open
lines. The open lines stay as they were: the marker is what settles them.

## ADRs

Offer an ADR only on `domain-modeling`'s three criteria, in its format. Write it to the session's
temp directory, not to `docs/adr/`, so it is attached to the ticket with the plan, as
[`plan-attachment.md`](plan-attachment.md) describes. A decision that misses the criteria goes in
the plan's Key decisions.

## Unattended

In `SKILL.md`'s unattended runs nobody answers the grill, so it answers itself. Every other rule in
this file still holds, writing nothing to the repo above all.

- The same self-grill rules apply in the unattended create form of `SKILL.md`, where a question on
  the escalation list ends the run before filing and nothing is filed. The run's report names the
  item's id, the question and its evidence instead of writing `QUESTION.md`, because there is no ticket to hold it.

- Work the design tree round by round, as `grilling` says. Before answering a question, gather its
  facts: the ticket and its Decisions, its parent and both their attachments, the boards, the code,
  the glossary, the ADRs and the repo's docs.
- In a batch, one design tree covers every ticket. A question on the escalation list ends only the
  tickets it decides: each of those gets its own `QUESTION.md`, and the rest are planned.
- **Settle every question yourself, and where you would have recommended an option, take it.** The
  planner decides everything that is not on the escalation list, so a worker finds it settled in the
  plan and has nothing to ask. That covers a product decision, a wording question, a trade-off
  between two behaviours, an open line such as "decide whether", and a screen's behaviour. Nobody
  answers an unattended grill, and a question left open only hands the worker a guess.
- The ticket's Decisions were made by a person and win over the plan and over your preference. Where
  the evidence differs, follow them in this order: the ticket's Decisions, then the decisions of the
  parent's plan, then the code and the docs.
- Record every question in the plan's "Decisions made without a person" section, with the answer
  and the reason for it. A reader must be able to overturn any one answer without rerunning the
  grill. Each bullet starts `Technical:` or `Product:`. A `Product:` bullet is no defect: it is how
  a product decision the planner settled is shown for the reviewer to check.
- **A screen's behaviour is settled in the plan.** When the work changes a screen and the ticket has
  no `**Behaviour:** settled` line, the plan carries the line
  `**Behaviour:** settled by the planner`, followed by each behaviour decision with its reason:
  what the person sees, what each control does, and what happens on an empty and a failed state.
  The board refuses the plan of such a ticket without it.
- **Stop only at an item of the escalation list.** The caller's brief gives the list, each item with
  its id. Only a question that falls on one of them needs a person: write `QUESTION.md` as
  [`plan-attachment.md`](plan-attachment.md)'s "An unattended run" section says, starting with
  `**Escalation:** <id>`, and write no plan. A decision of the ticket's that your plan cannot follow
  is the `contradicts` item, a recorded decision of the person's: stop on it, rather than writing a plan that
  goes against it. A `QUESTION.md` for anything else is refused. If the brief gives no list, no
  question is an item: settle every one, as above.

## Done

The session is done when no question is left open and the user confirms you share an
understanding. Do not write the plan before that confirmation. An unattended session is done when
the frontier is empty, with no confirmation to wait for.
