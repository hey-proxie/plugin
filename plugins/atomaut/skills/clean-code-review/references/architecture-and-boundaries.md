# Architecture and Boundaries

*From Clean Code, 2nd Edition — chapters "Clean Boundaries," "The Clean Architecture," "No Defect
in Behavior or Structure."*

## Table of contents

- [The Dependency Rule](#the-dependency-rule)
- [The layers](#the-layers)
- [Wrapping third-party code](#wrapping-third-party-code)
- [Learning tests and boundary tests](#learning-tests-and-boundary-tests)
- [When the boundary doesn't exist yet](#when-the-boundary-doesnt-exist-yet)
- [Rigidity, fragility, immobility](#rigidity-fragility-immobility)

## The Dependency Rule

> Source code dependencies must only point inward, toward higher-level policy.

Nothing in an inner circle may name anything declared in an outer circle — not a function, class,
variable, or data format. The outer circles are mechanism (frameworks, DBs, UI, external agencies);
the inner circles are policy (business rules). **This is architecture-scale DIP** — see
`references/solid-and-design.md` for the class-level mechanics (interfaces inverting the dependency
against the flow of control) that make this possible even when runtime control still flows outward
through the layers.

A system built this way is independent of frameworks (used as tools, not a mold you cram the system
into), independently testable (business rules testable with no UI/DB/web-server in the loop),
independent of UI, independent of the database, and independent of any external agency.

**When reviewing, the concrete check is**: does anything in the "policy" part of this code
(business rules, domain logic) *import* or *mention by name* anything from the "mechanism" part
(a specific ORM class, a specific HTTP framework type, a specific vendor SDK type)? If yes, that's
a Dependency Rule violation regardless of how clean the individual functions/classes are — this is
a different, higher-level finding than a functions/naming finding, and worth calling out
separately.

## The layers

- **Entities** — enterprise-wide (or, for a single application, just "the" application's) critical
  business rules; the least likely thing in the system to change in response to an external change
  like a new UI or a new database.
- **Use cases** — application-specific business rules; orchestrate entities without depending on
  UI, database, frameworks, or other external detail.
- **Interface adapters** — translate between the format the inner layers prefer and the format
  outer agencies want (MVC controllers/views, ORM row-mapping, presenters/view-models, external
  service clients).
- **Frameworks and drivers** — the outermost ring: web frameworks, DB drivers, UI toolkits.
  Explicitly meant to be replaceable detail, not the thing the rest of the system is built around.

**Data crossing a boundary should be simple** (DTOs / plain structures) **in whatever shape is most
convenient for the inner circle** — never pass an entity, a database row, or a framework-specific
object across a boundary; that's exactly the kind of outward-pointing dependency the Dependency Rule
forbids, just carried in data instead of in an import statement.

## Wrapping third-party code

**Define the boundary interface around what *your application* needs, not around everything the
vendor's SDK offers.** The book's own worked example (an IoT vendor integration, "Hydra"): the
wrapper class's methods (`broadcast()`, `handle_reply()`) are named and shaped for what the Hydra
application wants to do, not mirrored from the vendor's API surface — "It's important that the
interfaces at the boundary ... are about the application's needs and not about the vendor's
offerings." When reviewing an integration with a third-party library/vendor/framework, check
whether the wrapper's shape came from *your* domain vocabulary or was just copy-pasted from the
vendor's docs — the latter is a real finding even if the code technically works, because it means a
vendor swap would ripple through business logic instead of staying contained in the adapter.

This is the same idea as Hexagonal/Ports-and-Adapters architecture: business logic sits inside the
hexagon; the vendor SDK, the web framework, the concurrency mechanism (queues/processes/threads),
and object *construction* all sit at or outside the edge, wired together once during initialization.
**Concurrency and UI-framework mechanics belong in low-complexity, rarely-changing edge code — not
inside business logic** — if you see thread/queue/async plumbing mixed into domain logic, that's a
boundary violation worth flagging even if the code is otherwise well-organized.

## Learning tests and boundary tests

When integrating a third-party package, write **learning tests** — small tests that call the
third-party API exactly as your code intends to use it, purely to verify your understanding, before
wiring it into production code. Keep a set of **boundary tests** that exercise the third-party
interface the same way production code does; when the vendor releases a new version, rerun them —
if they fail, you've found an incompatibility before your users did, and you have concrete evidence
about whether to upgrade. If a codebase integrates a third-party dependency with zero tests
exercising that boundary, that's worth flagging as a real gap, separate from whatever coverage the
business logic has.

## When the boundary doesn't exist yet

If the other side of a boundary is genuinely unknown or undesigned (hardware not yet built, another
team's API not yet defined), **define the interface you wish you had**, expressed in your own
domain's vocabulary, and code against a fake/stub implementing it. When the real thing arrives,
bridge it with a single Adapter. This keeps you moving without coupling your code to guesses
about someone else's eventual API shape.

## Rigidity, fragility, immobility

The book names three structural failure modes, all describable independent of whether the code
currently produces correct output:

- **Rigid** — small requirement changes force disproportionately large changes across the codebase
  (e.g. adding one new type requires editing every `switch` statement that branches on that type,
  scattered across many methods and files).
- **Fragile** — changes in one place break things in seemingly unrelated places, because the design
  didn't actually isolate concerns the way it appeared to.
- **Immobile** — parts of the system can't be extracted, reused, or independently deployed, because
  they're inextricably woven through the rest of the system (a classic Dependency Inversion
  Principle violation — see `references/solid-and-design.md`).

**These are structural findings, distinct from correctness bugs, and deserve their own note in a
review even when the code under review works perfectly today** — a functionally correct system with
rigid/fragile/immobile structure is described in the book as potentially "effectively worthless"
because it becomes too costly to safely evolve. When you spot one of these three patterns, name
which one it is specifically — it sharpens the finding and points toward the right fix (rigidity/
fragility → look for a missing SRP/OCP boundary; immobility → look for a missing DIP boundary).
