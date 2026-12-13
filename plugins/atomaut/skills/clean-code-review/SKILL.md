---
name: clean-code-review
description: Review code against the actual principles in Robert C. Martin's "Clean Code: A Handbook of Agile Software Craftsmanship, 2nd Edition" — naming, comments, formatting, function design, SOLID, objects vs. data structures, testing (F.I.R.S.T., mutation testing), concurrency (shared state, locks, async, workers), architecture/boundaries, and code smells like rigidity/fragility/immobility. Use this whenever someone asks for a "clean code review," wants code checked against Clean Code principles, asks "is this clean code," "does this follow SOLID," "review this for readability/maintainability," or wants a second opinion on a function/class/file/diff/PR's structure and naming — even if they don't cite the book by name but are clearly asking about code quality, refactoring judgment, or "is this a code smell." Also use when asked to explain *why* something is or isn't clean code, or to teach/justify a refactor with the book's actual reasoning rather than generic advice.
version: 0.1.0
---

# Clean Code Review

Reviews code against the real content of *Clean Code, 2nd Edition* (Robert C. Martin) — not a
generic "best practices" pass. Every finding should be traceable to a specific chapter/principle
in the book, and the review should apply the book's own explicit judgment/anti-dogma guidance
rather than mechanically enforcing every heuristic as a hard rule.

## Workflow

### 1. Determine scope

Figure out what's actually being reviewed before opening any reference file:

- A single function/method → mostly `functions-and-methods.md`
- A class or small module → `objects-classes-data.md` + `solid-and-design.md`
- Test code → `testing.md`
- A diff/PR → whatever the changed files touch (functions, classes, tests — often several
  reference files at once)
- A whole file/module being audited cold → `naming-comments-formatting.md` first (cheapest to
  check), then whichever of functions/objects/SOLID/testing actually applies to what's in the file
- Something that spans files/services (a new integration, a layering question, "is this in the
  right place") → `architecture-and-boundaries.md`
- **Anything with threads, async, locks, queues, shared mutable state, workers or a request handler
  → add `concurrency.md`.** Its own chapter in the book, and easy to miss: concurrency defects hide
  behind code that reads perfectly. If the codebase's history mentions intermittent or unrepeatable
  failures, load it even when the diff looks single-threaded — "ignored as a one-off instead of an
  actual defect" is the book's own diagnosis of that situation. Single-threaded code counts whenever
  something runs later than the code around it: an event handler, a callback, a state update that a
  framework queues and applies after the current pass. The book defines concurrency as separating
  *what* gets done from *when*, and an event loop does exactly that.
- **A diff meant to change no behaviour** (a refactor, a migration, a rewrite to satisfy a linter)
  → add `concurrency.md` whenever it moves a write into a callback, a queue or a later pass. Its
  risk is in *when* a value is written and read, which tests that let each step finish do not see.
  Check each changed block on a transition, with an input changing alone and together with another
  input, not only on first run.

**Read `references/judgment-and-smells.md` first, every time**, regardless of scope — it sets the
tone (quality-as-speed, not quality-as-tax) and the exact rubric used below. It's short and it's
the thing most likely to get skipped in a rush, which is exactly when a review turns dogmatic.

### 2. Load only the relevant reference file(s)

Don't load all seven reference files for a five-line function. Progressive disclosure exists for a
reason — pull in `functions-and-methods.md` for a function review, add `solid-and-design.md` only
if a class/module boundary is actually in question, add `architecture-and-boundaries.md` only if
the code crosses a real boundary (vendor SDK, database, UI framework, another service). Reference
map:

| File | Covers |
|---|---|
| `naming-comments-formatting.md` | Names, comments (good vs. bad kinds), vertical/horizontal formatting, the Stepdown Rule's formatting side |
| `functions-and-methods.md` | Function size, one level of abstraction, PINCH heuristics, arguments (≤3, flags, output args), CQS, error handling, switch-statement placement |
| `objects-classes-data.md` | Objects vs. data structures, Law of Demeter/trainwrecks, hybrids, SRP for classes, hidden responsibilities, feature envy |
| `testing.md` | F.I.R.S.T., Arrange-Act-Assert / Single Act Rule, test cleanliness, acceptance tests, the Humble Object Pattern |
| `solid-and-design.md` | SRP/OCP/LSP/ISP/DIP in full, component cohesion (REP/CCP/CRP), the four Cs of continuous design |
| `architecture-and-boundaries.md` | The Dependency Rule, Clean Architecture's layers, wrapping third-party code, learning/boundary tests, rigidity/fragility/immobility |
| `concurrency.md` | SRP for concurrency, limiting shared-data scope, copies over sharing, the same races on one thread when a write is deferred, execution models (producer-consumer, readers-writers, dining philosophers), testing threaded code |
| `judgment-and-smells.md` | The anti-dogma stance, the Clean Code Debate appendix, viscosity as a finding, the finding rubric itself — **read this one every time** |

### 3. Apply principles with judgment, not dogma

`judgment-and-smells.md` has the full guidance; the short version: this book explicitly warns
against over-applying its own heuristics (its own appendix stages a debate about exactly this). Do
not:

- Demand decomposition past the point of clarity, or flag entangled-but-clear helper functions on
  principle
- Flag every argument list over 3, every concrete-type reference, or every CQS violation as a
  defect — check first whether it's one of the book's own accepted tradeoffs (`stack.pop()`, stable
  stdlib types, Go idiomatic error returns, a switch buried once at a boundary)
- Manufacture nitpicks to fill out every severity tier — an empty tier is a legitimate outcome
- Treat a missing comment as a defect unless the code is genuinely non-obvious even once well-named
  and well-structured

Every finding needs a citation to the specific principle/chapter (e.g. "SRP — SOLID Principles,"
"Law of Demeter — Objects and Data Structures"). If you can't name the principle, it's not a Clean
Code finding — either drop it or label it separately as a style note.

### 4. Report

Use this structure. Omit any tier with nothing in it — don't pad.

```markdown
## Clean Code Review

**Scope:** <what was reviewed>

### Must Fix
- **<short description>** (`file:line` if applicable) — <what's wrong, citing the principle>.
  Suggested fix: <concrete, minimal fix>.

### Should Fix
- (same shape)

### Consider
- **<short description>** — <the tradeoff, framed as a question/judgment call, not a command>.

### Worth Calling Out
- **<short description>** — <what this does well and why it matters>.
```

If you notice an obvious correctness bug while reviewing — a race condition, an unawaited async
call, data that's silently never persisted, an off-by-one — that isn't itself a Clean Code
principle violation, don't drop it just because it has no citation. Add a short, clearly separated
section after the four tiers:

```markdown
**Outside the Clean Code rubric** — no book principle behind these, but worth fixing:
- <the bug, plainly stated>
```

This keeps the four tiers strictly book-grounded (so citations stay trustworthy) while still
surfacing real bugs a careful reviewer would flag. Don't let this section become a dumping ground
for general nitpicks — reserve it for things that would actually break or corrupt something.

If reviewing a diff/PR rather than a whole file, scope findings to what the change touches or
plausibly should have cleaned up in passing (Boy Scout Rule) — don't turn pre-existing unrelated
mess in the same file into blocking findings.

If asked to *explain* rather than *review* (e.g. "why is this not clean code," "what would Clean
Code say about this pattern"), skip the four-tier report and just answer directly, still grounding
the answer in the specific chapter/principle and citing the concrete book example it comes from
(e.g. the Turnstile FSM for argument insulation, the Employee accidental-duplication example for
SRP, the Square/Rectangle problem for LSP) rather than a generic paraphrase.
