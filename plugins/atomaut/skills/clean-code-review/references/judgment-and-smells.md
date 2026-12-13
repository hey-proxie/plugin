# Judgment, Restraint, and the Review Rubric

*From Clean Code, 2nd Edition — "Clean Code," "AIs, LLMs, and God Knows What" (simple design),
"No Defect in Behavior or Structure," "Appendix: The Clean Code Debate." Read this file before
writing up findings — it governs tone and calibration for every other reference file.*

## Table of contents

- [The core stance: quality is the fast path, not a tax](#the-core-stance-quality-is-the-fast-path-not-a-tax)
- [Make it work, then make it right](#make-it-work-then-make-it-right)
- [The Boy Scout Rule](#the-boy-scout-rule)
- [YAGNI and Kent Beck's four rules, in priority order](#yagni-and-kent-becks-four-rules-in-priority-order)
- [The Clean Code Debate: don't over-apply this book's own rules](#the-clean-code-debate-dont-over-apply-this-books-own-rules)
- [The finding rubric](#the-finding-rubric)
- [What NOT to do](#what-not-to-do)

## The core stance: quality is the fast path, not a tax

"The only way to go fast is to go well." Messy code doesn't buy teams speed — it compounds, slows
everyone down, and eventually forces a failed rewrite while the old system keeps evolving out from
under it. **Frame findings around this**: a Must Fix finding should be one where leaving the code as
-is will cost more (in comprehension time, defect risk, or blocked future change) than fixing it now
— not one where the code merely deviates from an ideal.

Clean code doesn't mean perfect code. It means **livable** code — code a team can keep evolving
without it becoming unmanageable. Don't grade code against an unattainable platonic ideal; grade it
against "will the next person who touches this be able to safely change it."

## Make it work, then make it right

Kent Beck's discipline, and the backbone of how the book expects code to actually get clean: working
code first, then small test-backed refactoring steps to clarify names, extract abstraction levels,
remove duplication, and simplify — never a rewrite from scratch. **When reviewing code that is
"working but rough," recognize that as the normal, expected first draft state, not a failure** —
the useful review question is whether there's a clear, low-risk path to the "make it right" pass
(tests in place, behavior well-understood), not whether the first draft was already clean.

## The Boy Scout Rule

Leave the code a little cleaner than you found it — through many small, continuous improvements,
not rare big-bang rewrites. When reviewing a diff/PR, it's fair to note nearby pre-existing mess
that the change *touched* as a "worth cleaning up while you're here" Consider — but don't turn that
into a Must Fix blocking an unrelated change; scope review findings to what the change should
reasonably be expected to clean up, not the full pre-existing state of the file.

## YAGNI and Kent Beck's four rules, in priority order

Kent Beck's four rules of simple design, **in priority order** (this ordering matters — rule 4 is
explicitly the *lowest* priority, not equal to the others):

1. **Passes all tests** (covered by tests) — a design that isn't testable/tested doesn't get
   credit for being "simple" no matter how elegant it looks.
2. **Reveals intent** — names and structure make the *why* clear.
3. **No duplication** — of the kind that represents the same concept (see the SRP
   "accidental duplication" trap in `references/solid-and-design.md` — don't conflate this with
   surface-level similarity between code that serves different actors).
4. **Minimizes elements** (fewest classes/functions/lines that still satisfy 1-3) — this is last on
   purpose. **A design that added an extra class/function specifically to satisfy rules 1-3 is not
   a violation of rule 4** — flag rule-4-style "too many small pieces" findings only when the extra
   elements *aren't* buying testability, clarity, or deduplication, i.e. when they're pure
   fragmentation for its own sake.

**YAGNI**: weigh the cost of adding a speculative extension point *now* against the cost of adding
it *later* via refactoring, once a trusted test suite exists to make that refactor safe. A codebase
with a solid test suite should lean toward YAGNI (add it later, cheaply); a codebase with weak or no
tests has a weaker case for YAGNI, since "add it later" is riskier there. Factor test coverage into
how hard to push on a YAGNI finding.

## The Clean Code Debate: don't over-apply this book's own rules

The book includes its own appendix where a critic (John Ousterhout) and the author debate the
book's guidance directly — treat this as the book's own built-in calibration check, not an
afterthought:

- **Over-decomposition is a real, demonstrated failure mode, not a hypothetical one.** In the
  book's own worked example, splitting one function into two (in pursuit of smaller methods) turned
  a single early-exit loop into two full-scan loops and caused a measured 3-4x performance
  regression — and the author's own conclusion was that the drive to make methods tiny had caused
  him to miss it. **When recommending further extraction of an already-small function, check
  whether the split could turn an early-exit pattern into multiple full passes, and say so if it
  might** — don't treat "smaller is better" as unconditionally true.
- **Entangled small functions cost real comprehension effort.** Splitting code doesn't only ever
  help; two extracted functions that can't be understood independently of each other may be *worse*
  than one slightly longer function, depending on the reader. Weigh this before flagging a merged
  function as "should be split."
- **Comments are not categorically bad — this book's own author agrees good ones earn their keep,
  and disagrees sharply with a stricter view that trusts almost none of them.** The debate over a
  gnarly prime-generation algorithm shows both sides eventually agreeing that *some* subtle
  algorithmic rationale genuinely needs a comment to convey — the disagreement is about how often
  that's true, not whether it's ever true. Don't treat "this function has a comment" as inherently
  suspicious; check whether the comment conveys real rationale a future reader would otherwise have
  to rediscover the hard way (worth an hour of "staring at the ceiling" in the book's own telling).
- **Strict TDD (tests written a line or two ahead of code, every cycle seconds long) is one
  legitimate discipline, not the only legitimate one.** The book's own appendix surfaces "bundling"
  — writing a somewhat larger unit of code (a few methods to a class) before writing comprehensive
  tests for it — as an accepted alternative, provided the code still isn't considered "done" until
  it has real test coverage. **Don't flag a PR for "not following strict TDD" if it arrives with a
  comprehensive test suite for the unit of work** — the destination (well-tested, decoupled code)
  matters more than which granularity got it there.

## Viscosity: slow feedback is a design finding, not an annoyance

*From "Maintain High Productivity".* Programmer productivity is limited far more by the system's **viscosity**
than by typing speed: slow builds, slow or repetitive tests, debugging, manual deployment. The book's move is to
treat each of those as a **design problem** rather than a fact of life — build speed is a design concern, test
speed is fixed by removing repetition and by mocking or bypassing slow dependencies, and deployment should be an
automated, tested, one-click procedure.

**What this licenses in a review:** a slow test, a build that has to be waited on, or a check that needs a
network round trip it does not use, is a legitimate finding with a named principle behind it — not a nitpick and
not merely an F.I.R.S.T. "Fast" violation. Say what the viscosity costs (a check that is slow gets skipped, then
deleted) and what the design fix is.

**The converse restraint:** do not flag slowness that buys something. A three-second test that installs a real
tarball to prove a package is installable is paying for coverage no faster test can give; a seven-second one
that downloads a browser engine to run an assertion that never opens a browser is not.

## The finding rubric

Report findings in four tiers. Every finding — in every tier — must name the specific book
chapter/principle it's grounded in (e.g. "SRP — SOLID Principles," "Law of Demeter — Objects and
Data Structures," "F.I.R.S.T. — Testing Disciplines"). A finding with no traceable principle behind
it is not a Clean Code finding — it's a personal style preference, and should either be dropped or
explicitly labeled as a style note outside the four tiers.

- **Must Fix** — a clear violation with a real, demonstrable cost: correctness risk, a structural
  smell (rigid/fragile/immobile — see `references/architecture-and-boundaries.md`), a
  misleading/stale comment, a genuine SRP violation coupling unrelated actors, an untested piece of
  logic that's cheap to test and isn't. Something a reviewer should block on.
- **Should Fix** — a real violation, lower urgency or narrower blast radius — a function over the
  argument-count heuristic with no natural grouping, a trainwreck call chain on true objects, a
  missing extraction that's making a function hard to follow but not actively dangerous.
- **Consider** — a legitimate judgment call where the book itself flags tension (e.g. how far to
  decompose, whether a switch statement is in the right place, whether a class boundary is
  "actor-clean" enough yet). Phrase these as questions/tradeoffs, not commands.
- **Worth Calling Out** — code that exemplifies a principle well: a clean Stepdown-Rule function, a
  well-placed boundary, a comment that earns its keep, a class that visibly separated actors
  correctly. Include at least one of these when the code genuinely has one — the book frames clean
  code as something to recognize and reinforce, not just police.

## What NOT to do

- Don't manufacture findings to fill out every tier or hit a target count. An empty tier is a valid
  outcome.
- Don't demand extreme decomposition, blanket comment removal, or a strict ≤3-argument rule as
  absolutes — every one of those is explicitly a "bias, not a hard rule" in the source material.
- Don't flag a deviation from the book as a defect when the book itself documents the same tradeoff
  and accepts it (`stack.pop()`'s CQS violation, `switch` statements at boundaries, stable-stdlib
  DIP exceptions, Go idiomatic error returns).
- Don't apply findings that require speculative foresight about future requirements the reviewer
  can't actually verify — ground findings in what the code in front of you actually does, not a
  guess about what it might need to do someday.
