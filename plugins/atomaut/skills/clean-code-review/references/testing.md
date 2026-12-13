# Tests

From Clean Code, 2nd Edition — chapters "Testing Disciplines," "Clean Tests."

## Table of contents

- [Why tests matter this much](#why-tests-matter-this-much)
- [F.I.R.S.T.](#first)
- [Arrange-Act-Assert and the Single Act Rule](#arrange-act-assert-and-the-single-act-rule)
- [Test code has its own cleanliness standard](#test-code-has-its-own-cleanliness-standard)
- [Coupling tests to production code](#coupling-tests-to-production-code)
- [Acceptance tests](#acceptance-tests)
- [The limits of testing](#the-limits-of-testing)

## Why tests matter this much

A fast, trusted test suite is what makes the Boy Scout Rule *possible* — without it, every cleanup
is a gamble, so nothing gets cleaned. Tests are also executable, unambiguous documentation of
behavior — often more reliable than prose, because prose drifts from the code and tests fail loudly
when they do. When reviewing, a missing test isn't just "risk" in the abstract: it's a missing
guarantee that anyone will ever be willing to refactor this code again.

**Writing tests alongside the code tends to produce more decoupled, testable designs** — a class or
function that's hard to test is very often also a class or function with too many responsibilities
or too many hidden dependencies. If a reviewed function is hard to write a test for, that's a
functions-and-classes finding as much as a testing finding — point back to
`references/functions-and-methods.md` / `references/objects-classes-data.md` for the underlying
fix rather than just asking for "more tests."

## F.I.R.S.T

A useful test is:

- **Fast** — slow tests get skipped, then abandoned. Watch for tests that hit real databases,
  networks, or the filesystem where a fake/in-memory substitute would do.
- **Isolated** — one test's setup or failure shouldn't depend on another test having run, or on
  shared mutable fixtures/global state.
- **Repeatable** — same result every run, in any environment, in any order. Flag reliance on system
  clock, random values, or external services without seams to control them.
- **Self-validating** — pass/fail should be a boolean the test itself asserts, not something a human
  has to read output to judge.
- **Timely** — written close to the production code it covers, not "we'll add tests later" (which
  tends to mean never, or tests retrofitted to match whatever the code happens to do rather than
  what it should do).

## Arrange-Act-Assert and the Single Act Rule

Structure each test as **Arrange** (set up the scenario) → **Act** (the one behavior under test) →
**Assert** (check the outcome). The classic "one assert per test" guidance is better understood as
**the Single Act Rule**: a test can contain several assertion statements and still be clean, as long
as they're all verifying one logical action/fact (e.g., several `assertTrue` calls checking
different facets of one comparison result). What you're actually checking for is **tests that
perform more than one Act** — multiple unrelated actions each followed by their own assertions
crammed into one test — because when that test fails, it's not obvious which action broke.

**Composed test results / custom test-DSL helpers are a legitimate way to compress a noisy multi-
field assertion into one readable line** — don't flag a well-named test helper method as "hiding
logic"; it's the same instinct as extracting a well-named production function, applied to test code.

## Test code has its own cleanliness standard

**Tests may trade a bit of runtime efficiency for readability in ways production code shouldn't —
but test code must still be clean.** A test suite that's grown unreadable is genuinely worse than no
tests at all: unreadable tests lose the team's trust, then get skipped, then get deleted, and the
team is back to fearing every change. When reviewing test files, hold them to the same naming/
function-size/duplication standards as production code — a giant, copy-pasted, unnamed-magic-number
test file is a real finding, not a lower bar because "it's just tests."

## Coverage is not the measure — and mandates backfire

**A coverage mandate is a self-fulfilling prophecy**: ask for 75% and you get 75% and no more. Invert it and
one quarter of the system has insufficient tests — and it is usually the *hardest* quarter, because the code
that is hard to test is the code that was written without testability in mind. The book is explicit that
"mandates are a bad idea" and "the coverage number is never what's important."

So do not write a finding that says "coverage is below X". Write the finding about *why* the untested code
resists testing, which is one of four things the book names: it **lacks clarity**, **lacks cohesion**, **lacks
conciseness**, or has **deep dependency chains** that force a test to reshape the code to inject them. Each of
those points at a real fix; a coverage number points at nothing.

**Mutation testing** is the tool the book offers for the question coverage cannot answer: coverage says a line
ran, mutation testing says whether any test would *notice* if that line changed. A **surviving mutation** is a
line that is executed but unasserted. When a codebase has high coverage and low confidence, this is the gap —
worth recommending where the tests look thorough but the team still fears changing the code.

## Coupling tests to production code

**Good tests express intent independently of the production implementation**, not as a mirror of
it — a test suite that just re-encodes the production code's internal table/branch structure will
break on every refactor even when behavior hasn't changed, which defeats the entire purpose of
having tests (safety to refactor). If a reviewed test appears to assert on implementation details
rather than observable behavior, that's worth flagging even if the test currently passes — it's a
latent cost, not a current bug.

## Acceptance tests

Acceptance tests specify requirements as executable tests — ideally authored or signed off by
whoever owns the requirement (BA/QA/product), automated by engineers, and run in the continuous
build. Once one passes, it becomes part of the definition of done and should stay in the build
permanently; a previously-passing acceptance test that starts failing is treated as an emergency,
not something to `@Ignore` and revisit later.

## The limits of testing

Not everything is cheaply testable — hardware boundaries, some third-party frameworks, and
inherently subjective outputs (visual/UX judgments) are legitimate exceptions. The right response
there is to make that surface **as small, simple, and isolated as possible** (the Humble Object
Pattern: push all the untestable logic into a thin wrapper with nothing else in it, and put every
bit of testable logic somewhere else) — not to give up on testing the surrounding logic because one
small part resists it.
