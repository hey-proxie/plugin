# Multi-repo and cross-team tickets

Read this only when the work spans more than one repository, or when another team owns part of it. A single-repo
ticket does not need any of it.

The format itself is in [`ticket-format.md`](./ticket-format.md).

## Structure

Create one epic, then one child story per repo, parented to it with `CreateIssue`'s `parent: {id}` field. Create the
epic first, so the children have its UUID to attach to.

Each child gets its own plan, and an acceptance criterion for each epic decision that binds it.
[`plan-attachment.md`](./plan-attachment.md) says how. A child is often picked up without its epic being read.

## Order the children upstream first

A package has to ship before its consumers can use it. Order the children the way the merges have to happen:

```text
shared libraries  ->  shared components  ->  the platform shell  ->  the apps that consume them
```

The release of an upstream package is work. Give it its own step between the package change and the first consumer
that depends on it. A plan that goes straight from "add the util" to "use the util" is missing a publish, and the
consumer ticket will sit blocked with nobody knowing why.

Name the package, not the repo, whenever the repo is a monorepo. `ui-settings` and `shared-react-utils` tell the
assignee where to start. A bare monorepo name does not.

## Ownership

Read the target repo's `CODEOWNERS` before asserting who owns a change. They differ across repositories, and some
are not what you would guess: a repo may split ownership by path, with packaging and governance sitting with one
group and each test suite with the engineers who own the feature under test.

## Another team owns part of the work

Do not create tickets in another team's name. They own their board.

1. Call the dependency out once, at the epic level.
2. Add the relation on the specific story, pointing at their real issue by its UUID: `{isBlockedBy: <uuid>}` for a
   hard dependency, `{isRelatedTo: <uuid>}` for a soft one. Both go in `CreateIssue`'s `relationships`, or in
   `UpdateIssue`'s `issueRelations` for a story already filed. Neither clears an existing relation.
3. Never auto-notify. Offer to draft a heads-up for their lead instead, and let a person send it.

## Linear hygiene

Pin a one-line reference to the epic at the top of the project description, and keep the existing description below
it. Do not enumerate the children there. That list goes stale the first time a story is split.

If the work has a delivery shape, add outcome-first milestones and assign the stories to them. A shape that works
for most platform work: a read-only walking skeleton, then an MVP, then the full lifecycle.

## Report

When the run finishes, report every ticket created: the ID, the title, and the URL. For multi-repo work, also
report the dependency order, so the reader knows which PR has to merge first.
