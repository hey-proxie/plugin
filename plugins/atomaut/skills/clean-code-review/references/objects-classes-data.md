# Objects, Data Structures, and Classes

From Clean Code, 2nd Edition — chapters "Objects and Data Structures," "Clean Classes."

## Table of contents

- [The core antisymmetry](#the-core-antisymmetry)
- [The Law of Demeter and trainwrecks](#the-law-of-demeter-and-trainwrecks)
- [Hybrids — the worst of both worlds](#hybrids--the-worst-of-both-worlds)
- [Choosing OO vs. procedural per part of the system](#choosing-oo-vs-procedural-per-part-of-the-system)
- [What makes a class clean](#what-makes-a-class-clean)
- [Finding hidden responsibilities](#finding-hidden-responsibilities)
- [Don't refactor speculatively](#dont-refactor-speculatively)

## The core antisymmetry

**Objects hide data and expose behavior. Data structures expose data and have no meaningful
behavior.** These are near-exact opposites, and the choice between them is not aesthetic — it
determines what kind of change is cheap and what kind is expensive:

- **Procedural code** (functions operating on plain data structures) makes it *easy to add new
  functions* without touching existing data structures, but *hard to add new data types* — every
  function that switches on type has to grow a new case.
- **OO code** (polymorphic methods on typed objects) makes it *easy to add new types* (a new
  subclass slots in without touching existing code) but *hard to add new behavior* — a new method
  means touching every implementing class.

**When reviewing a design decision between these two, the right question is "what is this part of
the system more likely to need next: new data types, or new operations over stable data?"** — not
"which style is more OO/more modern." A large enterprise's data schema is typically stable while
its business-rule *behaviors* change constantly (favor OO/polymorphism there); an IDE's editing
*behavior* is stable while the set of supported *languages/data shapes* grows constantly (favor
data structures + procedures there). Judge each part of a codebase on its own volatility profile.

## The Law of Demeter and trainwrecks

A method of class `C` should only call methods on: `C` itself, an object it created, an object
passed in as an argument, or an object held in one of `C`'s instance variables — not on objects
*returned* by any of those. Violations show up as **trainwrecks**:

```java
final String outputDir = ctxt.getOptions().getScratchDir().getAbsolutePath();
```

**Whether this is actually a Demeter violation depends on whether `ctxt`/`Options`/`ScratchDir` are
objects or data structures.** If they're objects, this chain exposes internal structure that should
have been hidden — flag it. If they're plain data structures with public fields
(`ctxt.options.scratchDir.absolutePath`), Demeter simply doesn't apply, because data structures are
*supposed* to expose their shape. Don't flag a long field-access chain on a DTO/data-transfer object
as a Demeter violation — check what kind of thing is being chained through first.

**The fix, when it does apply, is "Tell the Other Guy," not just re-splitting the chain into more
local variables.** Splitting `ctxt.getOptions().getScratchDir().getAbsolutePath()` into three
statements doesn't fix the Demeter violation — it just moves it. The real fix is asking what the
caller actually wanted to *do* with that path (e.g., open a scratch file) and telling the owning
object to do that directly: `ctxt.createScratchFileStream(classFileName)`. When you find a
trainwreck, look downstream at what the extracted value is used for before recommending a fix.

## Hybrids — the worst of both worlds

A class that has both significant behavior *and* public fields/accessors that expose its internals
is a **hybrid**, and hybrids are actively worse than either pure objects or pure data structures:
they make it hard to add new functions (because there's real behavior to keep consistent) *and*
hard to add new data (because external code already depends on the exposed shape). This is a
reliable Should-Fix-or-higher finding: recommend picking a lane (encapsulate fully, or strip the
behavior out into a separate function/service operating on a plain data object) rather than leaving
it straddling both.

Note: JavaBean-style getter/setter pairs around private fields are usually just a data structure
wearing a disguise ("quasi-encapsulation... provides no other benefit") — don't credit a class as
"properly encapsulated" just because its fields are private if every field has a public
getter+setter pair with no other behavior.

## Choosing OO vs. procedural per part of the system

**`switch`/`if-else` chains that select on a type code are not inherently wrong** — see
`references/functions-and-methods.md` for the narrow case where they're fine (buried once, at a
boundary, building polymorphic objects). But a `switch` on type repeated across many methods
(`renderShapes`, `dragShapes`, `eraseShapes`, ...) is the textbook symptom of choosing the wrong
side of the OO/procedural tradeoff for that part of the system: every new type change touches every
one of those methods, which is both **rigid** (many places to change) and **fragile** (each one is a
chance to miss a case) — and if the type and its logic are woven through the whole system this way,
the design is also **immobile**: those pieces can't be extracted and shipped/reused independently,
which is a Dependency Inversion Principle violation (see `references/solid-and-design.md`).

Converting every such switch to polymorphism is *not* automatically the fix, though — the classic
counter-example: if the *next* likely change is a brand-new method across all types (e.g., adding
`renderDropShadow()` to every shape) rather than a brand-new type, the polymorphic design forces you
to touch every single class, while the original switch-based version only requires editing the one
function. **Before recommending "replace this switch with polymorphism," check which kind of change
is actually more likely for this code** — don't apply it as a blanket rule.

Also flag the reverse case if you see it: OO code straining to add a new cross-cutting operation
(touching every subclass to add one method) where the actual change pattern has been "new
operations," not "new types" — that's a signal the design picked the wrong side of the tradeoff.

## What makes a class clean

A class is **small and cohesive** with **one reason to change** (Single Responsibility Principle —
full detail in `references/solid-and-design.md`), has a name that concisely summarizes what it
does, and its public interface's apparent single responsibility actually holds up once you read the
method bodies (not just the class diagram).

**SRP for classes is not "one method per class."** Kent Beck's four rules of simple design (tests
pass, reveals intent, no duplication, minimal elements) explicitly pull in tension — rule 4 (fewest
elements) exists precisely to stop over-fragmentation into classes/methods that add no value. Most
real codebases err toward large, muddled, multi-purpose classes rather than over-fragmented ones —
calibrate findings to which failure mode the code in front of you is actually exhibiting.

## Finding hidden responsibilities

**A class's UML/public-interface view often understates how many actors it serves — reasons to
change frequently hide inside method bodies**, especially inside conditionals that encode a policy
decision. A `checkIn` method with a single line like:

```java
if (holding.dateLastCheckedIn().after(holding.dateDue())) { //late?
```

is a policy decision (what counts as "late") sitting unnamed inside an unrelated method — and it's
a second, separate reason for the containing class to change, distinct from whatever else the
method does. Two-step fix worth recommending:

1. **Extract the predicate** into a named method (`isLate(holding)`) — this alone removes the need
   for the inline comment, since the name now carries the meaning the comment used to.
2. **Move it to the class that owns the data it interrogates** (feature envy check — if the
   extracted method mostly calls methods on some *other* object to compute its answer, e.g. it asks
   `holding` two or three questions, it belongs on `Holding`, not on the class you found it in).

Apply the same lens to any method that computes something primarily from another object's data —
that's feature envy, and "move it to where the data lives" is almost always the right fix
regardless of which specific fields are involved.

## Don't refactor speculatively

**SRP/OCP compliance is judged against real, demonstrated change pressure — not applied
prophylactically.** Most codebases already violate SRP constantly; that's normal, not an emergency.
When you spot an SRP or OCP violation that isn't currently causing pain and isn't on the path of the
change actually being reviewed, note it as a **Consider**, not a **Must Fix** — recommend fixing it
"when the next real change touches this area," not immediately as speculative cleanup. This mirrors
the book's own restraint: "rather than go find code to change, wait for the next demand for change."
