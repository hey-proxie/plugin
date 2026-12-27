# Goal labels

Every ticket carries exactly one label from the **Goal** group in Linear. The group is
single-select, so Linear refuses a second Goal on one ticket.

This file holds the procedure for picking one, not the list. Step 7 reads the list from the live
workspace with `ListIssueLabels` (`view: {type: "Team", team: {id}}`, `includeGroups: true`,
`select: {name: true, description: true, group: true, isGroup: true}`, reading further pages while `page.hasMore`
is true): the Goal labels are the entries whose `group` is `Goal`. Where Linear has a description on
a Goal label, that is what the goal means. Read it there rather than guessing from the name.

## Pick the Goal

Take the first rule that applies:

1. **The caller already named one.** A brief, or the request form of an unattended create, that names
   a Goal fixes it. Use the name, after the verbatim check in Step 7.
2. **The ticket is a child, or is filed under a parent.** Take the parent's Goal, unless the work
   clearly serves another one. Read the parent with `RetrieveEntities`, selecting `labels`.
3. **Otherwise, the Goal whose outcome the Done-when moves.** Ask what the ticket changes for someone,
   and pick the Goal that change serves. If two fit, take the one the Done-when measures.
4. **None fits.** Interactive: ask, and recommend one Goal. Unattended create: nobody answers and the
   Goal is no item of the escalation list, so take the Goal that comes closest, and record the choice
   and its reason under "Decisions made without a person".

The Step 11 report gives the chosen Goal and the rule that picked it, in one line.
