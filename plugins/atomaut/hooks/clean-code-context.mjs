#!/usr/bin/env node
/**
 * PreToolUse: hands over the Clean Code lens that applies to the file being edited.
 *
 * Advisory, never blocking. It exists because the gate arriving at the end of a turn
 * is the expensive way to learn a principle — and because most of the
 * `clean-code-review` skill is *judgment a diff cannot carry*, so it cannot be
 * detected and must be injected instead. Injecting beats linking: a pointer only
 * helps someone who follows it.
 *
 * What it hands over depends on what the file is, because the skill's own workflow
 * says to load only the relevant reference: a test file gets the testing lens, a
 * contract or query module gets boundaries, a component gets functions and naming.
 * Everything gets the anti-dogma calibration, because that is the piece most likely
 * to be skipped in a rush and exactly when a review turns dogmatic.
 */
import { emit, readHookInput } from '../scripts/hook-io.mjs'

const input = readHookInput('advisory')
const { findRepoRoot, toRepoRelative } = await import('./turn.mjs')
const { setProjectRoot } = await import('../scripts/repo.mjs')
const { isCleanCodeSource } = await import('./clean-code.mjs')
const quiet = () => emit({ suppressOutput: true })

const filePath = input.tool_input?.file_path
if (!filePath) quiet()

const repoRoot = findRepoRoot(filePath)
if (!repoRoot) quiet()
setProjectRoot(repoRoot)

const file = toRepoRelative(filePath)
if (!isCleanCodeSource(file)) quiet()

/**
 * The calibration, always sent.
 *
 * Straight from the skill's `judgment-and-smells.md`, which it says to read every
 * time. Without it the rest reads as a checklist, and a checklist applied to this
 * book produces exactly the over-decomposition its own appendix argues against.
 */
const CALIBRATION = [
  'Clean Code applies with judgment, not as a checklist. The book ships an appendix in which a critic',
  'debates the author about over-applying these heuristics, and the author concedes several points:',
  '',
  '  - Over-decomposition is a demonstrated failure, not a hypothetical. Splitting one function in the',
  "    book's own worked example turned a single early-exit loop into two full scans and cost 3-4x.",
  '  - Two entangled small functions can be worse than one slightly longer one.',
  '  - Comments are not categorically bad. A comment carrying rationale a reader would otherwise have',
  '    to rediscover earns its keep; the author says so explicitly.',
  '  - <=3 arguments, small functions and CQS are biases, not rules. The book breaks CQS for',
  '    `stack.pop()` on purpose and explains why.',
  '',
  'Grade against "can the next person safely change this", not against an ideal. Quality is the fast',
  'path, not a tax: a Must Fix is where leaving it costs more than fixing it now.',
].join('\n')

const LENSES = [
  {
    when: (path) => /\.test\.tsx?$/.test(path),
    title: 'Testing',
    lines: [
      'F.I.R.S.T. — Fast, Isolated, Repeatable, Self-validating, Timely.',
      'Arrange-Act-Assert, and the Single Act Rule: several assertions about one action is clean; two',
      'unrelated actions each with their own assertions is not, because a failure will not say which broke.',
      'Test code is held to the same naming and duplication standard as production code — an unreadable',
      "suite loses the team's trust, then gets skipped, then deleted.",
      "Assert observable behaviour, not the implementation's internal shape, or every refactor breaks the",
      'tests without any behaviour changing — which defeats the point of having them.',
      'A well-named test helper is the same instinct as an extracted function; it is not "hiding logic".',
    ],
  },
  {
    when: (path) => /\/(contract|queries|utils)\//.test(path),
    title: 'Boundaries and design',
    lines: [
      'The Dependency Rule: source dependencies point inward, toward policy. Nothing in the inner circle',
      'names anything in the outer one — not a type, not a data format.',
      'Wrap third-party code around what *this app* needs, not around what the vendor offers; a wrapper',
      "shaped like the vendor's docs means a vendor swap ripples through business logic.",
      'Data crossing a boundary should be simple, in the shape the inner circle prefers.',
      'Name the structural failure when you see it: rigid (a small change forces many edits), fragile (a',
      'change breaks something unrelated), immobile (a piece cannot be extracted). Those are findings even',
      'when the code works today.',
      'SRP is about actors, not about doing one thing: if two callers who would ask for different changes',
      'share a helper, the sharing itself is the finding (the accidental-duplication trap).',
    ],
  },
  {
    when: () => true,
    title: 'Functions, naming and comments',
    lines: [
      'Every statement in a function should sit one level of abstraction below its name; mixed levels are',
      'the canonical smell, because the reader cannot tell policy from incidental detail.',
      'Stepdown Rule: each function is followed by the ones one level below it, so the file reads top-down.',
      'Boolean flag arguments are close to always worth flagging — the function is doing two things gated',
      'by a parameter, and the call site tells the reader nothing. Split into two named functions.',
      'Prefer <=3 arguments; if four are cohesive enough to pass together, they are probably an object.',
      "Output arguments break the reader's expectation that data flows in through arguments and out",
      'through the return.',
      'One word per concept — amount/fee/price/cost for one idea is a naming defect, not four synonyms.',
      'A comment is a confession that the code did not say it. Weigh every one against a better name or',
      'an extracted function first — then keep it if it carries rationale, a warning, or amplification.',
      'Never leave a comment that has drifted from the code beside it. That is the one comment failure the',
      'skill calls a Must Fix, because it actively misleads.',
    ],
  },
]

const ASYNC_LENS = [
  '',
  'This file touches async or shared state, so the concurrency lens applies:',
  '  - Keep concurrency plumbing out of domain logic; it is a reason to change in its own right.',
  '  - Severely limit the scope of shared data. Every extra place that can write it is a place to forget',
  '    a guard, and the next writer is the defect — a Must Fix even with no observed bug.',
  '  - Prefer copies over sharing, and independent workers over coordinated ones.',
  '  - Never dismiss an intermittent failure. It is the defect reporting itself.',
  '  - Do not assert a race you cannot demonstrate. Name the structural property instead (shared scope,',
  '    mixed concerns, an oversized critical section) — that is checkable by reading.',
]

const lens = LENSES.find((entry) => entry.when(file))

emit({
  hookSpecificOutput: {
    hookEventName: 'PreToolUse',
    additionalContext: [
      `Clean Code lens for ${file} — ${lens.title}.`,
      '',
      ...lens.lines.map((line) => `  ${line}`),
      ...(/(async|await|Promise|useQueries|new Map\(|new Set\(|^export let)/m.test(
        input.tool_input?.new_string ?? input.tool_input?.content ?? ''
      )
        ? ASYNC_LENS
        : []),
      '',
      CALIBRATION,
      '',
      'The Stop gate will raise any candidate it can read in the diff and ask for a disposition:',
      '  <file>:<line> <principle> — fixed|keeping|n/a: <why>',
      'A reasoned `keeping` passes. Deciding as you write is cheaper than deciding at the gate.',
    ].join('\n'),
  },
})
