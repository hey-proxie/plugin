# SOLID and Mid-Level Design

*From Clean Code, 2nd Edition — chapters "The SOLID Principles," "Component Principles,"
"Continuous Design."*

## Table of contents

- [SRP: one actor, not one function](#srp-one-actor-not-one-function)
- [OCP: extend without modifying](#ocp-extend-without-modifying)
- [LSP: substitutability](#lsp-substitutability)
- [ISP: don't depend on things you don't need](#isp-dont-depend-on-things-you-dont-need)
- [DIP: depend on abstractions you control](#dip-depend-on-abstractions-you-control)
- [Component cohesion (REP/CCP/CRP)](#component-cohesion-repccpcrp)
- [The four Cs of continuous design](#the-four-cs-of-continuous-design)

## SRP: one actor, not one function

**The single biggest misreading of SRP is "a module should do one thing."** That's the function-
level "one thing" rule (see `references/functions-and-methods.md`), not SRP. SRP is:

> A module should be responsible to one, and only one, *actor* — a group of one or more
> stakeholders who would ask for the same kind of change.

The tell-tale failure mode is **accidental duplication**: an `Employee` class with `calculatePay()`
(owned by Accounting/CFO), `reportHours()` (owned by HR/COO), and `save()` (owned by DBAs/CTO) looks
cohesive, but if `calculatePay()` and `reportHours()` share a helper like `regularHours()`, a change
requested by Accounting can silently corrupt HR's numbers — two unrelated actors were coupled
through code that merely *looked* like harmless shared logic. **When reviewing a shared
helper/utility function, check whether its callers actually represent the same actor/stakeholder —
if not, flag the sharing itself, not just the helper's design.** Standard fixes: split by actor into
separate classes around shared plain data, optionally reunited behind a Facade.

## OCP: extend without modifying

> A software artifact should be open for extension but closed for modification.

The practical test: **when a plausible near-future requirement arrives, how much *existing* code
would have to change?** Good design pushes that number toward zero by (a) separating
responsibilities (SRP) and (b) pointing dependencies *away* from the things you want to protect
(DIP). The component that should be most protected is whichever one holds the highest-level
business policy — protect it by making everything else depend on it, never the reverse.

**A useful review question**: "if component A should be protected from changes in component B, does
B depend on A, or does A depend on B?" If the thing you want stable is the one with outgoing
dependencies on volatile details, that's an OCP-relevant finding worth raising even if nothing is
broken yet.

## LSP: substitutability

> If for every object o1 of type S there is an object o2 of type T such that programs using T are
> unaffected when o1 replaces o2, then S is a subtype of T.

In practice: **implementations/subtypes of a shared contract must be interchangeable without the
caller needing to know or care which one it got.** The canonical violation is Square-as-a-
Rectangle (mutating width/height independently breaks the invariant a caller expects from
`Rectangle`), but the same shape shows up constantly in service integrations — e.g. one REST
provider among several using a slightly different field name than the shared contract promises.

**Every LSP violation is a latent OCP violation** — the only way to compensate for a type/service
that doesn't honor the shared contract is an `if` that special-cases it in the caller, which is
exactly the kind of modification-on-extension OCP exists to prevent. When you see a per-vendor or
per-implementation `if`/`switch` guarding otherwise-polymorphic code, trace it back to which
implementation broke the contract — that's usually the real fix, not the `if` itself.

## ISP: don't depend on things you don't need

> Don't force clients to depend on things they don't use.

A narrow interface with only the methods a given caller actually uses avoids two costs: needless
recompilation/redeployment when an unrelated method on a fat interface changes (sharpest in
statically-typed/compiled languages, softer but not absent in Java/C#, closer to absent in Ruby/
Python), and — the deeper concern — **inheriting a used-thing's own baggage.** If your code depends
on framework `F`, and `F` is bound to database `D`, a `D` feature you never touch can still break
your build or your deployment. **When reviewing a dependency (an import, a required interface, a
framework choice), the review question is "does this bring in more than what's actually used?", not
just "is this interface too big in the abstract."**

## DIP: depend on abstractions you control

> High-level policy should not depend on low-level detail; low-level detail should depend on
> high-level policy.

Source-code dependency direction and runtime control flow can point in opposite directions — that's
the entire trick. Inserting an interface between a high-level caller and a low-level implementation
makes the *implementation* depend on the interface (which the high-level side owns), inverting what
would otherwise be a direct dependency on volatile detail.

**Practical rules, framed as warnings, not absolutes** (a pragmatic programmer will violate these
regularly; the point is to notice when you're doing it):

- Don't reference volatile concrete classes directly — reference the abstraction.
- Don't derive from volatile concrete classes.
- Don't override concrete functions (you inherit their dependencies when you do) — make the
  function abstract instead and provide multiple implementations.

**Stable platform/stdlib types (e.g. `java.lang.String`) are fine to depend on directly** — DIP is
about *volatile* concretions, the code your team is actively changing, not about eliminating every
concrete reference on principle. **Flagging every concrete-type reference as a DIP violation, or
insisting on wrapping stable stdlib types behind interfaces "just in case," is over-application —
the book explicitly warns against the interface explosion that results from treating this as a hard
rule.** DIP violations that are genuinely unavoidable (object construction) should be gathered into
a small number of concrete components (an Abstract Factory, a `main`/composition-root module) rather
than scattered — that containment is the actual fix, not zero concrete dependencies anywhere.

## Component cohesion (REP/CCP/CRP)

Three forces that pull in different directions when deciding what belongs in a deployable unit
(package/module/library):

- **REP (Reuse/Release Equivalence)** — "the granule of reuse is the granule of release." Things
  grouped into one component should share a real theme and be releasable together with real version
  numbers and release notes; a reusable component with no coherent release story will not actually
  get reused safely.
- **CCP (Common Closure)** — SRP restated at the component level: gather modules that change for
  the same reasons/at the same times into one component, and keep modules that change for different
  reasons in different components, so a typical change only forces one redeploy.
- **CRP (Common Reuse)** — don't force a consumer to depend on modules it doesn't actually use
  alongside the ones it does; unrelated modules bundled into the same component create unnecessary
  recompilation/redeployment/failure coupling, exactly like the ISP concern above but at the
  package/library level.

These three principles are explicitly in tension (REP/CRP pull components together around what's
reusable/releasable, CCP pushes toward splitting by what changes together) — when reviewing package/
module boundaries, name which force the current boundary seems to be optimizing for, and whether
that's actually the dominant concern for this part of the system.

## The four Cs of continuous design

A running checklist for evaluating whether a design is staying healthy as it evolves, applied
continuously rather than as a one-time review gate:

- **Clarity** — is intent extracted into well-named functions/cohesive data groupings, or left
  implicit in a tangle?
- **Confirmability** — is the design actually covered by tests that were written *with* the design
  (not bolted on afterward to hit a coverage number)?
- **Conciseness** — does the code say exactly what's needed with no unnecessary noise? (Concise is
  not the same as short — see the anti-dogma note in `references/judgment-and-smells.md` about
  over-decomposition making code *less* concise in the ways that matter.)
- **Cohesion** — do the pieces that are grouped together actually belong together (same actor, same
  reason to change), per SRP above?

Real duplication (the same concept, encoded twice, that will need to change in lockstep) hurts all
four Cs at once and is worth flagging; *accidental* similarity between two bits of code that happen
to look alike today but serve different actors/reasons-to-change should not be merged just because
it reduces line count (see the SRP accidental-duplication trap above).

## The Main Sequence, and how much to make of it

*From "Component Principles".* A component sits somewhere between fully abstract/stable and fully
concrete/unstable. The **Main Sequence** is the ideal line between those endpoints, and distance from it is
`D = |A + I - 1|` — near zero means the component's abstractness matches its stability; a high value marks a
candidate for restructuring. The failure shapes it catches are a component that is **too abstract for how
stable it is**, or **too unstable for how concrete it is**.

**Calibration, from the book itself:** these metrics are "mainly theoretical aids". In practice developers use
an informed sense of stability and abstractness rather than computing `D`. So cite the *shape* — "this concrete
module is depended on by many others, which makes it rigid" — and do not turn a review into a metrics exercise
or ask anyone to compute `D` before merging.
