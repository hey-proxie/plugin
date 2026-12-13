# Functions and Methods

*From Clean Code, 2nd Edition — chapters "Clean Functions," "Function Heuristics," "The Clean
Method," "One Thing."*

## Table of contents

- [Small, and one level of abstraction](#small-and-one-level-of-abstraction)
- [The Stepdown Rule](#the-stepdown-rule)
- [Switch statements](#switch-statements)
- [The PINCH heuristics](#the-pinch-heuristics)
- [Arguments](#arguments)
- [Flag and output arguments](#flag-and-output-arguments)
- [Command Query Separation](#command-query-separation)
- [Error handling](#error-handling)
- [When has enough extraction happened?](#when-has-enough-extraction-happened)

## Small, and one level of abstraction

Functions should be small — the book's own trajectory over six decades went from 3,000-line
functions down to "a dozen lines or less." A function's block bodies (`if`/`else`/`while`) reading
like well-written prose is the target:

```java
if (employee.shouldBePaidToday())
    employee.pay();
```

**All statements in a function should sit at one level of abstraction, one level below the
function's name.** The canonical smell is a function whose lines span wildly different abstraction
levels — e.g. a `statement()` method that loops over rentals (high-level), switches on movie type
to compute pricing (mid-level), and increments a raw counter (`frequentRenterPoints++`, low-level)
all in one body. Mixed abstraction levels are confusing because the reader can't tell whether a
given line is essential policy or incidental detail — and once details start mixing with policy,
more details tend to accrete (broken-windows effect).

**Fixing it is refactoring, not rewriting**: make it work first, then extract each abstraction
level out into its own well-named function. "First, make it work. Then, make it right."

## The Stepdown Rule

Organize code as a top-down narrative: each function is followed by the functions one abstraction
level below it, so reading top-to-bottom means descending one level of detail at a time. A
`makeStatement()` that reads as `clearTotals(); makeHeader(); makeDetails(); makeFooter()` — where
each of *those* in turn calls the next level down — is the textbook shape. This is what "functional
decomposition" meant in the structured-programming era, and it's still the right lens for judging
whether a large function should be split and in what order the pieces should appear in the file.

**Entanglement is a real cost, not free.** Splitting a large function into several small ones can
create functions that are *entangled* — you can't understand one without understanding the other.
Some entanglement is tolerable if the functions still step down cleanly and are positioned in
Stepdown order; the book is explicit that this is a judgment call with a genuine opposing view
(John Ousterhout would rather merge entangled functions back together). Don't treat "these two
extracted functions reference each other's context" as an automatic Must Fix — weigh it against
whether the split actually improved readability.

## Switch statements

`switch`/`if-else` chains that select behavior by type are hard to keep small and inherently do
"N things," which tends to violate SRP and OCP simultaneously — worse, the same switch usually gets
duplicated across every method that needs to branch on that type (`renderShapes`, `dragShapes`,
`eraseShapes`, `rotateShapes`, ...), and every one of them needs the new case when a type is added.

**The fix is polymorphism**, but with a specific, bounded rule — don't demand blanket
"eliminate all switches": *a switch is tolerable if it appears exactly once, lives in a low-level/
concrete module (often the object-creation code, i.e. an Abstract Factory), and exists only to
construct the polymorphic objects the rest of the system will use.* See
`references/objects-classes-data.md` for the full OO-vs-procedural tradeoff this sits inside
(sometimes a switch is the *right* call, when new functions are more likely than new types).

## The PINCH heuristics

A clean function should be Pure, Insulated, Nameable, Contextual and Homogenous
(the book spells this PINCH but presents the ideas in a different order — Nameable, Insulated,
Homogenous, Contextual, Pure):

- **Insulated** — every argument and return value is a coupling to the caller. Fewer couplings,
  simpler function. A finite-state-machine example (`TurnstileEvents`/`TurnstileActions` behind an
  abstract `TurnstileFSM`) shows the ideal: callers only see no-argument event methods; state,
  transitions, and action wiring are completely hidden behind the interface.
- **Homogenous** — every line one level below the function name (see above). The `Chirality`
  example is worth citing when a reviewed function returns an unnamed magic value (`+1`/`-1`/`0`)
  instead of a small enum/named type — a few extra lines and a tiny bit of CPU cost buys a lot of
  reader clarity, and that trade is almost always worth recommending.
- **Nameable** — descriptive *and* convenient. Descriptive means the name is a verb/verb-phrase
  that's slightly more abstract than the implementation (`average(a, b)`, not
  `addAtoBandDivideBy2`). Convenient means short enough to not be a chore to call — and **the two
  pull against each other in proportion to scope size** (see naming-comments-formatting.md).
- **Contextual** — every function lives inside a context (class, module, file) with a public/
  private boundary. When judging whether a function is "well named," check it against its context's
  boundary, not in isolation — a name that's fine as a private helper might be too vague as a public
  entry point and vice versa.
- **Pure** — *purity is an externally observed property, not an internal one.* A function counts as
  pure if nothing outside it can observe any side effect, even if it mutates local variables or even
  a locally-scoped helper object internally. Don't flag internal mutation as an impurity problem by
  itself — check whether the mutation is visible to any external observer. Purity matters because
  pure functions are trivially testable, composable, cacheable, parallelizable, and immune to most
  concurrency hazards. Partial purity (wrapping an impure operation like `fopen`/`fclose` so the
  system is restored to its original observable state afterward, e.g. `openAndDo`) is a legitimate
  pattern worth recognizing, not a hack.

## Arguments

**Prefer ≤3 declared arguments** (not counting the implicit receiver/`self`/`this`). This is
presented as a personal heuristic, not an absolute — flag it as "Consider," not "Must Fix," unless
the argument list is clearly unmanageable (5+, no natural ordering, easy to transpose). Zero-arg and
one-arg calls are the easiest to read and call correctly; beyond three, the number of ways to get
the argument order wrong grows fast and IDEs help less on the *reading* side than the *writing*
side.

**When there are legitimately more than three cohesive values, that's usually a sign they should
already be an object** — "if four things are so cohesive that they can be passed, as a unit, into a
function, then why aren't they already an object?" Recommend grouping into a parameter object, a
hash/dict with named keys, or fields on the containing class (which is one of the reasons OO helps:
it gives you a context to hold values instead of threading them through every call).

**Keyword/named arguments** (where the language supports them — C#, Ruby, Clojure hashmaps, Python)
relax the "≤3" concern somewhat, since order-transposition risk goes away.

## Flag and output arguments

**Boolean flag arguments are close to always worth flagging.** `getMonths(false)` tells the reader
nothing at the call site about what `false` means — the function is doing two different things
gated by the flag, which is itself a One-Thing violation. The fix is almost always to split into
two named functions (`getLongMonthNames()` / `getShortMonthNames()`). Exception: simple property
setters like `setFlag(boolean)` on an object are fine — this is about *behavioral* branching
disguised as a parameter, not every boolean parameter categorically.

**Output arguments** (`out`/reference parameters used to smuggle a second return value out of a
function) violate the reader's basic expectation that data flows in through arguments and out
through the return value. Prefer: multiple return values (Go, Python, Ruby — with the caveat that
Ruby's multi-return is a mutable array, handle with care), a small returned object/tuple, splitting
into two functions, or — in OO code — letting the receiving object hold the result as state that's
queried afterward (`stats.calculate(list); stats.getMean();`).

## Command Query Separation

**CQS: a function should either change state (a command) or answer a question (a query), not
both.** The canonical bad example is `boolean set(String attr, String value)` returning
success/failure, leading to ambiguous call sites like `if (set("username", "unclebob"))` where it's
unclear whether `set` reads as a verb or an adjective. Splitting into `attributeExists(...)` +
`setAttribute(...)` removes the ambiguity.

**This is a real principle worth citing, but the book itself violates it deliberately and
explains why** — `stack.pop()` both mutates and returns, and that's an accepted, common tradeoff.
The cost of strict CQS here is concurrency (an un-atomic pop can race) and, in languages like C++,
exception-safety around the assignment operator. **Don't flag every command/query hybrid as a
defect — check whether it's a deliberate, well-understood tradeoff (like `pop`) versus an
accidental one (like the ambiguous `set`).**

## Error handling

**Prefer exceptions to returned error codes** where the language supports them — error codes force
the caller to check and branch immediately, cluttering the happy path; exceptions let the normal
logic stay clean and centralize error handling in one place. Where a language doesn't have
exceptions (Go), returning a value alongside an error is an accepted, idiomatic convention — don't
flag idiomatic Go error returns as a Clean Code violation just because "exceptions are preferred."

**Extract error handling into its own function** when a try/catch (or equivalent) starts to dominate
a function's body — a function that handles errors should mainly do error handling, not mix it with
the happy-path logic.

## When has enough extraction happened?

A function "does one thing" when no further extraction would improve abstraction, clarity, or
locality — this is a judgment call, not a countdown to zero lines. See
`references/judgment-and-smells.md` for the appendix debate on over-decomposition: extracting a
large function into tiny pieces can measurably *hurt* both readability (scattered, entangled call
graphs) and performance (a single early-exit loop split into two full-scan loops caused a documented
3-4x slowdown in the book's own worked example). When recommending further extraction, check that
it actually clarifies rather than just shrinking line counts.
