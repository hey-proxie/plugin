# Naming, Comments, Formatting

From Clean Code, 2nd Edition — chapters "Meaningful Names," "Comments," "Formatting."

## Table of contents

- [Names](#names)
- [Comments](#comments)
- [Formatting](#formatting)

## Names

**Say what you mean, mean what you say.** Reject cute/slangy/culture-dependent names
(`HolyHandGrenade` for a delete function, `whack()` for `kill()`, `eatMyShorts()` for `abort()`).
Clarity beats entertainment value every time.

**One word per concept.** If one module says `amount`, another `fee`, another `price`, another
`cost` for the same idea, that's a naming defect, not four acceptable synonyms — flag it. A
consistent lexicon (a "ubiquitous language") is a real productivity boon; inconsistency forces
readers to constantly re-verify whether two names mean the same thing.

**Solution-domain vs. problem-domain names.** Below the domain level, in pure implementation, CS
terms/pattern names/algorithm names are the right call (`AccountVisitor`, `JobQueue`, `FIFO`) — no
need to translate every technical concept into business language. Above that level, use the
domain's own vocabulary so it stays legible to someone who knows the business but not the
codebase. A finding that says "this should use domain language" only holds if the code in question
actually sits at the domain level — don't demand it in a low-level utility.

**Meaningful context, not gratuitous context.** Loose primitives crying out for a class is
*Primitive Obsession* — e.g., separate `latitude`/`longitude` floats instead of a `GeoLocation`, or
a bare `state` variable that could mean "US state" or "state-machine state" until you see it in
context. The fix is a class/struct/namespace that gives the group an identity, not a comment
explaining what the variable "really" means. The opposite failure is gratuitous context: prefixing
every class in a "Gas Station Deluxe" app with `GSD`, or naming a class `GSDAccountAddress` when
`Address` (used as `accountAddress` at the call site) says the same thing with less noise and
without wrecking IDE autocomplete.

**Function/variable name length is inversely proportional to scope size.** A name used everywhere
(`average`, `File.open`) earns to stay short and convenient; a name used only inside one small,
detailed context (a private method on a derived class, e.g. `addSalesReceipt` inside
`CommissionedEmployee`) can and should be longer and more descriptive, because convenience matters
less there and precision matters more. Flagging a long private-helper name as "too verbose" without
checking its scope is not a real Clean Code finding — the book explicitly predicts and endorses
long names deep in a call hierarchy.

**Keyword/named arguments** (Python, C#, Ruby, Clojure) are worth calling out as an opportunity
when a function takes several optional/boolean-shaped parameters positionally — `sort(pets,
reverse=True)` beats a bare positional boolean.

**Renaming is normal, not risky.** "All good writing is based on revision" — a name that turns out
wrong once the code's shape becomes clearer should be changed, not defended out of fear. Don't
treat "this name is different from what it used to be" as a smell on its own.

## Comments

**The core framing: a comment is a confession of failure**, not a virtue. "The proper use of
comments is to compensate for our failure to express ourselves in code." That doesn't mean zero
comments — it means every comment should be weighed against "could this instead be a better name,
an extracted function, or an explanatory variable?" first.

**Comments do not make up for bad code.** If code needs a comment to be understood *and* the code
itself is tangled, the fix is to clean the code, not to annotate the mess. But if the code is
already about as clear as it can be and there's still non-obvious *rationale* behind it, a comment
earns its keep.

**Good comments** (cite the specific kind when flagging a missing comment, or when defending an
existing one against removal):

- **Legal/copyright headers** — fine, ideally collapsed by the IDE, ideally pointing at an external
  license doc rather than embedding full legal text.
- **Informative comments** that state something not obvious from the signature/call site — e.g. a
  comment noting a regex matches a specific timestamp format, or that a method follows a named
  design pattern's canonical naming convention.
- **Explanation of intent** — *why* a decision was made (e.g. "we sort our own type higher because
  X"), which code alone usually cannot carry.
- **Clarification** of an argument/return value you can't change (third-party/stdlib), e.g.
  annotating a block of `assertTrue` calls so the reader doesn't have to decode each comparison by
  hand. (Note: the book flags that clarifying comments carry real risk of being *wrong* — a
  clarifying comment is not automatically trustworthy just because it's well-intentioned; verify it
  against the code before treating it as ground truth.)
- **Warning of consequences** — "don't run unless you have time to kill" on a slow test, or "not
  thread-safe, construct one per use" on a stateful helper — these prevent real, costly mistakes.
- **Amplification** — flagging that an easy-to-skim line (e.g. a `.trim()` call) is doing something
  load-bearing that a skimming reader would otherwise gloss over.
- **Public API doc comments** (Javadoc and equivalents) — genuinely valuable for public interfaces,
  but held to the same standard as any other comment: they can still be misleading, stale, or
  nonlocal, so don't wave them through unread.

**Bad comments — flag and recommend deletion or replacement:**

- **Redundant/mumbling comments** that just restate what a well-named line already says.
- **Stale or lying comments** — comments whose accuracy has drifted from the code near them (very
  common once other lines get interposed between a variable and its explanatory comment). Treat any
  comment you can't verify against the current code as a *lying comment* candidate, not a citation
  of truth.
- **Comments too intimate with the author's private mental model** — only decodable once you've
  already reverse-engineered the algorithm, at which point the comment adds nothing.
- **Mandated/journal/noise comments** — comments that exist only to satisfy a process (mandatory
  Javadoc on an obvious getter, position markers, attribution/byline comments, changelog-in-code).
  Source control owns history and authorship; the source file shouldn't.
- **TODOs and commented-out code checked into the codebase.** Either do the work, delete the need
  for it, or track it in the team's backlog — don't let it rot in the file.
- **Comments as a crutch for bad code** — if you find yourself wanting to write a comment that
  explains what a tangled block of code does, the fix is very often to extract that block into a
  well-named function or predicate instead (see `references/functions-and-methods.md` and
  `references/objects-classes-data.md`).

**When reviewing, distinguish "this comment is unnecessary" from "this comment is actively wrong."**
The second is a Must Fix (it will actively mislead future readers); the first is often just a
Consider, since some teams' comment culture tolerates more redundancy than the book's ideal.

## Formatting

**Small files, vertical density.** Related concepts should sit close together with blank-line
separation from unrelated concepts — a source file's vertical layout should mirror a well-organized
essay: opening concept up top, decreasing detail as you scroll down.

**Variables near their use.** Instance variables should live in one predictable place (top or
bottom of the class, whichever the team standardizes on); local variables should be declared close
to where they're used, not hoisted to the top of a long function out of old habit.

**The Stepdown Rule.** Code should read top-down like a narrative: each function is followed by the
functions one level of abstraction below it, so a reader descends through detail naturally instead
of jumping around the file. This is as much a formatting/ordering concern as it is a functions
concern — see `references/functions-and-methods.md` for the full mechanics and worked example.

**Horizontal formatting.** Favor short lines; use whitespace to show operator precedence and
grouping without going overboard on manual alignment (manual column-alignment of `=` signs etc. is
a common over-formatting habit that adds maintenance cost for little payoff and tends to draw the
eye to the wrong thing when it drifts out of alignment after an edit).

**One shared team style, automated.** Formatting review findings should be about actual
readability harm (dense unreadable blocks, inconsistent indentation that obscures scope, unrelated
concepts crammed together) — not about a team's chosen style differing from the reviewer's
personal taste. If the repo has a formatter/linter enforcing a house style, defer to it; don't
re-litigate settled style choices as Clean Code findings.
