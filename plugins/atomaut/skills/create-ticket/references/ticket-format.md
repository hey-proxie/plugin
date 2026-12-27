# Ticket format

How a Linear ticket is written. Read this at ticket-creation time, alongside
[`goals.md`](goals.md) for the mandatory Goal label.

Do not write a numbered Implementation Steps section: it pre-empts the engineer's design. Write pointers and
outcomes, and leave the design open.

Tier the detail to the work. A one-line config change does not get an epic's treatment.

## Epic

A phase of work, or an effort that spans more than one repo.

- **Why, and who for.** Lead with the outcome, not the activity. State who is blocked today and on what.
- **Diagnosis.** What is actually wrong or missing. One paragraph, specific.
- **A north-star scenario.** One short narrative of the world once this is done.
- **Conforms to.** Link the ADRs and RFCs that already decided the model. Do not re-decide them in the ticket.
- **Out of scope.** Explicit. This is the field that stops scope creep six weeks later.
- **Dependencies.** See [`multi-repo-tickets.md`](./multi-repo-tickets.md) for the cross-team rule.

## Story

One releasable slice.

- **Outcome first.** What a user or an operator can do afterwards that they cannot do now.
- **Acceptance criteria as Given / When / Then.** Concrete examples, not restated requirements. The rules that make
  these worth writing are below.
- **Out of scope.** Explicit, same as an epic.
- **Pointers.** Real file paths and prior art in the codebase. Do not paste code into the ticket.
- **Blocked by.** For a hard dependency, use `CreateIssue`'s `relationships` field with `{isBlockedBy: <uuid>}`,
  not a sentence in the body.

## Task or bug

Terse. The outcome, a short checklist of observable results, and a pointer to where to start. Nothing else.

## Acceptance criteria

Write them as Given / When / Then. [`gherkin-guidelines.md`](./gherkin-guidelines.md) is the full specification, and
it governs `.feature` files for automation. A ticket's acceptance criteria are not a `.feature` file, so apply this
subset of it:

1. One behaviour per scenario. Two behaviours means two scenarios.
2. `Then` states an observable outcome. "It works" is not an outcome. Name what changed, what the user sees, or what
   the system reports.
3. Domain language, not plumbing. No CSS selectors, no SQL, no HTTP paths, unless the behaviour genuinely lives at
   that layer.
4. Prefer state over navigation. "Given the user is signed in as an org admin" beats a tour through the login form.
5. Concrete, realistic values. Real device names and real amounts, not `foo` and `bar`.
6. Strict Given, then When, then Then. Use `And` to continue a phase. Never repeat a phase.

Example:

```text
Given a device list filtered to site "DM-Akron", on page 3
When the site filter changes to "DM-Camden"
Then the list shows page 1 of the new result set
And the URL no longer carries a `page` parameter
```

Every decision that binds the ticket also gets a scenario, including a decision recorded only in a parent's plan. A
reviewer, or a worker checking its own diff, checks the acceptance criteria. A decision left out of them can ship
unbuilt with every criterion met.

## Done-when

Every ticket's Done-when is written in two parts, as headings under `## Done-when`, spelled exactly:

```markdown
## Done-when

### Before merge

- <line>, proven by <a named test or a runnable check against the branch>

### After merge (who runs it)

- <line>. <who runs it>, <when: after which release is installed>, with <the command and what a pass looks like>
```

A Before-merge line never needs a released version, a person's secrets or a live machine. The reviewer holds the pull
request to every Before-merge line, and an unmet one blocks the merge, so a line nobody can meet before the merge
would block it for good.

A line that does need one of those goes under After merge, and names who runs it, so the pull request can say how
and by whom. The Before-merge part then names the stand-in check that can run on the branch (a command, with its
cleanup), because a proof that can only exist after the merge is not a decision to hand a reviewer.

A ticket with nothing to prove after merge writes `None.` under After merge, so a reader can tell "nothing" from
"forgotten".

The board quotes this section to the pull request's reviewer, who cannot read Linear, and tells it that a line under
After merge is not a merge condition. Keep both headings spelled as above, or the reviewer reads a part of the
contract as the whole of it.

## Voice

Every ticket is read by a person. Write it the way you would write it to that person.

- Lead with the outcome. Put the conclusion in the first sentence, and the supporting detail after it.
- Use "As a ... I want ... so that ..." only when there is one clear actor and it reads naturally. It is never
  mandatory, and forcing it onto infrastructure work produces nonsense.
- No em-dashes or en-dashes as connectors. Use a full stop, a comma, or brackets, or rewrite the sentence.
- Straight quotes, not curly.
- Bold for real emphasis only. Not on every label.
- Avoid the rule-of-three cadence, and avoid "not just X, but Y".
- Vary sentence length. Drop buzzwords.
- No "Generated by Claude Code" footer, and no robot emoji.

## Decisions

A decision the grill made that meets `domain-modeling`'s three ADR criteria is attached to the ticket as its
own ADR file, so the description names it and points to the attachment rather than restating it. Any other decision
the work rests on goes in the attached plan's Key decisions, not the description. When that decision
sets what the work must deliver, it is also an acceptance criterion, as the section above says.

## Team and label conventions

UI work carries the `ui` label. Resolve the team from the live Linear workspace, never from a list written down
anywhere, including this file.

## Lines the board reads

The board reads three lines in a ticket's description. Write each one exactly as shown, on a line of its own.

- `**Screen:** yes`: the ticket changes a screen. A ticket with the `ui` label counts too, so the
  line is for a tracker that has no such label.
- `**Decisions:** settled`: the grill's answers are written into the ticket, and every open line in
  its Acceptance, Done-when and Open-check is settled. It goes after those answers.
- `**Behaviour:** settled`: a screen ticket's behaviour pass is written into the ticket. A screen
  ticket carries it as well as `**Decisions:** settled`, since each is separate.

A ticket that changes a screen carries `**Screen:** yes`. A grilled ticket carries
`**Decisions:** settled` (and `**Behaviour:** settled` for a screen ticket) once its decisions are written
into it.

A screen ticket that no person has grilled has no `**Behaviour:** settled` line, and it is not held for one. Its
planner settles the behaviour and writes `**Behaviour:** settled by the planner` in the plan, not in the ticket,
followed by each decision with its reason. Never write that line in a ticket's description: it records a
decision the planner made, and the board reads `**Behaviour:** settled` there as a person's answer. An unattended
create is no exception: it files the ticket without that line, and the behaviour it settles goes in its plan.
