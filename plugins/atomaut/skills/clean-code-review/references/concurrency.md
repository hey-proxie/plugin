# Concurrency

*From Clean Code, 2nd Edition — chapter "Concurrency" (Brett L. Schuchert). The book states that
everything in it "applies equally to services and microservices."*

## Table of contents

- [Why it needs its own lens](#why-it-needs-its-own-lens)
- [The three myths, and what to say instead](#the-three-myths-and-what-to-say-instead)
- [The defence principles](#the-defence-principles)
- [Deferred writes: the same race on one thread](#deferred-writes-the-same-race-on-one-thread)
- [Execution models: name the one you are looking at](#execution-models-name-the-one-you-are-looking-at)
- [Reviewing concurrent tests](#reviewing-concurrent-tests)
- [What a concurrency finding looks like](#what-a-concurrency-finding-looks-like)

## Why it needs its own lens

**Concurrency is a decoupling strategy**: it separates *what* gets done from *when* it gets done. In
single-threaded code the two are so tightly coupled that a stack backtrace tells you the state of the whole
application. Decoupling them can improve throughput and structure — the system becomes "many little
collaborating computers rather than one big main loop" — but it also removes the reader's ability to know the
state by looking.

The scale of the problem is worth quoting, because reviewers routinely under-rate it: for two threads running
`return ++lastIdUsed;` the book counts **12,870 possible execution paths** through that one line, rising to
**2,704,156** if the field is a `long`. Most produce correct results. Some do not.

**The review-critical consequence: "Concurrency bugs aren't usually repeatable, so they are often ignored as
one-offs instead of actual defects."** When a codebase's history contains intermittent failures that were
attributed to cosmic rays, a flaky environment, or "it passed on the rerun", that is itself a finding — the
team has been discarding evidence. Treat a known-intermittent failure as an unfixed defect, not as noise.

## The three myths, and what to say instead

Cite these directly when a review meets one:

| Myth | What the book says |
|---|---|
| Concurrency always improves performance | Only when there is **a lot of wait time that can be shared** between threads or processors. Neither situation is trivial. |
| Design does not change when writing concurrent programs | The design of a concurrent algorithm "can be remarkably different" — decoupling *what* from *when* has a huge effect on structure. |
| You don't need to understand concurrency if a web server handles it | You had better know what your server is doing, and how to guard against concurrent update and deadlock. The decoupling a server gives you "is far less than perfect." |

And the balanced version: concurrency incurs overhead in both performance and extra code; correct concurrency
is complex even for simple problems; and it often requires a fundamental change in design strategy.

## The defence principles

### SRP: keep concurrency code separate from other code

Concurrency is "complex enough to be a reason to change in its own right", so it deserves its own module.
The book's three reasons, useful verbatim in a finding:

- concurrency code has its own life cycle of development, change and **tuning**;
- its challenges are different from, and usually harder than, non-concurrent code's;
- the number of ways miswritten concurrency fails is challenging enough without the surrounding application
  logic mixed in.

**Review check:** is thread/lock/queue/async plumbing interleaved with domain logic? That is the finding, even
if the code is correct today. See also `architecture-and-boundaries.md` — concurrency mechanics belong in
low-complexity, rarely-changing edge code.

### Corollary: limit the scope of shared data

Every additional place shared data can be updated makes three things more likely: you forget to protect one
(which breaks *all* the code touching that data), the guarding logic gets duplicated (a DRY violation), and the
source of a failure becomes even harder to find than it already was.

**Recommendation from the book:** "Take data encapsulation to heart; severely limit the access of any data that
may be shared." A shared mutable structure reachable from several modules is a Must Fix even with no observed
bug, because the *next* writer is the defect.

Keep critical sections **small**. Oversized synchronized regions cause subtle bugs and can collapse
throughput — the fix is a narrow explicit locking strategy, not a bigger lock.

### Corollary: use copies of data

Avoid sharing at all where you can: copy and treat as read-only, or let each thread collect into its own copy
and merge in a single thread afterwards. The book explicitly answers the performance objection — the cost of
extra object creation and collection is usually repaid by avoiding the intrinsic lock, and is worth measuring
rather than assuming.

### Corollary: threads should be as independent as possible

Each thread ideally lives in its own world: its data comes from an unshared source and lives in local
variables, so it behaves as if it were the only thread and has no synchronization requirements. The
`HttpServlet` example is the shape to aim for — everything arrives as parameters.

**Recommendation:** partition data into independent subsets that independent threads can own.

### Know your language and library

Use the provided thread-safe collections; use a threading framework (Java's `Executor`) for unrelated tasks;
prefer non-blocking solutions; and know which library modules are *not* thread safe. A hand-rolled lock where
the standard library has a tested primitive is a real finding.

## Deferred writes: the same race on one thread

`return ++lastIdUsed;` breaks because a read and the write that depends on it are separated, and another
update lands between them. Single-threaded code does the same whenever a write is deferred: a value copied
into a cache, a field or a reference by a callback that runs later, or a state update that a framework
queues and applies after the current pass. Nothing is preempted, but reads and writes no longer happen in the
order of the lines. Two shapes recur, and a rewrite that moves a write later can create either one.

- **A stale copy feeding a read-modify-write loses updates.** A handler reads a copy, computes the next value
  from it and writes the result back, and the copy is only refreshed after that write is applied. Two events
  that land before the refresh both start from the same old value, and one update is lost, exactly as with
  `++lastIdUsed`. A reader that only displays the copy shows one stale frame, which is cosmetic. A reader that
  writes back what it read is a finding, not a negligible gap, so ask that question of every reader of a
  deferred copy. The fix keeps one writer: compute each update against the current value at the moment it is
  applied, with an update function or an atomic operation, rather than against a copy.
- **Queued writes in one pass: the last one wins, even when it was computed from what an earlier one
  replaced.** When writes are queued and applied together (a batched UI state update, an ORM unit of work, a
  transaction), a read later in the same pass still sees the value from before every queued write. If one
  block resets a value and a later block derives its own write from that value, the later write is computed
  from the old value, applied after the reset, and undoes it. Check every pair of blocks in one pass where one
  writes what the other reads.

**Testing them.** A test that lets each step finish before the next, such as a helper that flushes the queue
between events, cannot fail on either shape. Fire the events with no chance for the deferred write to land
between them, and assert the combined result. For queued writes, assert the outcome after the transition
(what is shown, selected or expanded), not only the value the reset cleared. This is the book's "jiggling"
applied to an event loop: make the rare ordering happen on purpose.

## Execution models: name the one you are looking at

Naming the model sharpens a finding and points at the known hazards. The book covers:

- **Producer-Consumer** — producers put work in a bounded queue, consumers take it. The queue is a bound
  resource, so producers wait for space and consumers wait for work, and the two signal each other. Look for:
  a queue with no bound, or waiting implemented as polling.
- **Readers-Writers** — coordinating shared readable state against writers, balancing correctness, throughput
  and fairness. Look for: starvation of one side, and stale reads treated as acceptable without saying so.
- **Dining Philosophers** — competing for shared resources. Look for: deadlock, livelock, starvation.

The hazards to name explicitly: **deadlock, livelock, starvation, stale data**, and throughput collapse.

## Reviewing concurrent tests

Threaded code needs testing discipline beyond `testing.md`'s F.I.R.S.T., because the failures are rare,
timing-dependent and platform-specific:

- **Do not dismiss a spurious failure.** It is the defect reporting itself. This is the single most
  review-relevant rule in the chapter.
- **Make threaded code pluggable and tunable** so thread counts and timings can be varied by a test.
- **Run under varied loads and on varied platforms**, because threading behaviour is platform-specific and
  preemption differs.
- **Instrument the code** to expose ordering bugs — the book describes "jiggling", deliberately inserting
  `wait`/`sleep`/`yield` at chosen points so orderings that would otherwise be rare actually occur.
- **Startup and shutdown deserve their own attention**: graceful shutdown of a producer/consumer pair is
  called out as a place failures hide.

## What a concurrency finding looks like

Ground it the same way as any other finding, and prefer the structural statement over a speculative race:

- *"Shared mutable state reachable from N modules — Limit the Scope of Data, Concurrency."* Say how many
  places write it.
- *"Thread plumbing interleaved with domain logic — SRP for concurrency, Concurrency."*
- *"An intermittent failure recorded as a one-off — Concurrency."* Cite the book's own line about bugs being
  ignored because they don't reproduce.
- *"A critical section covering more than the shared access — Concurrency."*
- *"A read-modify-write against a copy that is refreshed later — Concurrency, the `++lastIdUsed` race on one
  thread."* Name the two events that land before the refresh and the update that is lost.

Do **not** manufacture a race you cannot demonstrate. "This looks racy" without a mechanism is speculation of
the kind `judgment-and-smells.md` rules out; instead name the structural property (shared scope, mixed
concerns, oversized critical section) that makes races possible, which is checkable by reading. A deferred
copy read by a handler that writes back what it read is a mechanism, not speculation: name the two events,
and prove it with a test that fires both before the copy is refreshed.
