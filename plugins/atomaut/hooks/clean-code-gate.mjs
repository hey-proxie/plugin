#!/usr/bin/env node
/**
 * Stop gate: refuses to finish while a Clean Code candidate in the diff has no
 * disposition.
 *
 * Encodes the `clean-code-review` skill so the review does not have to be asked
 * for. The reasoning behind the *shape* of this gate — why it raises candidates and
 * demands dispositions rather than blocking on thresholds — is in
 * `clean-code.mjs`; the principle-to-mechanism map is in `README.md`.
 *
 * Two independent gates, for two different failures:
 *
 * 1. **A lying comment.** Blocks outright. The skill separates "unnecessary" from
 *    "actively wrong" and calls the second a Must Fix, because it will mislead the
 *    next reader. No disposition is offered: a comment naming a symbol that is not
 *    there is not a judgment call.
 * 2. **Everything else.** Blocks until each candidate carries a named principle and
 *    a verdict. `keeping` with a reason passes — the book's own accepted tradeoffs
 *    are all expressible that way, and a gate that could not accept one would
 *    contradict the appendix in which the author agrees the heuristics get
 *    over-applied.
 *
 * Fails open where it cannot judge (no repo, no changed source, no transcript).
 * A gate that fires on every turn in an
 * environment it cannot read gets disabled, and a disabled gate checks nothing.
 */
import { existsSync, readdirSync, readFileSync } from 'node:fs'
import { dirname, join, resolve, sep } from 'node:path'

import { capped, emit, readHookInput } from '../scripts/hook-io.mjs'

const input = readHookInput('gate')
const { candidatesIn, changedSourcePaths, cleanCodeTemplate, isCleanCodeSource, staleCommentsIn, untestedExports, verifyCleanCode } =
  await import('./clean-code.mjs')
const { narrowToTurn, resolveRepoRoot, toolPathsFromTranscript, withoutHookFeedback } = await import('./turn.mjs')
const { projectRoot, setProjectRoot } = await import('../scripts/repo.mjs')
const allow = () => emit({ suppressOutput: true })

// Without this a block would re-enter the gate with the same diff and loop.
if (input.stop_hook_active) allow()

let transcript = ''
try {
  transcript = readFileSync(input.transcript_path ?? '', 'utf8')
} catch {
  transcript = ''
}

// The repo is a property of the edit, not of the session. See `resolveRepoRoot`
// for the order and why each step is there. `CLAUDE_PROJECT_DIR` is the directory
// Claude started in, which is the repo only when it was started there — and a git
// command run in a non-repo returns nothing, which is indistinguishable from a
// clean tree.
const repoRoot = resolveRepoRoot(transcript, input.cwd, isCleanCodeSource)

if (!repoRoot) allow()
setProjectRoot(repoRoot)

/**
 * The branch diff, narrowed to the files this turn actually touched.
 *
 * `resolveRepoRoot` picks the tree; this picks the files inside it. Without it a
 * session that only `cd`'d into a checkout collects every candidate on whatever
 * branch it was standing on, and is asked to dispose of code it never opened. See
 * `narrowToTurn`.
 */
const changed = narrowToTurn(changedSourcePaths(), toolPathsFromTranscript(transcript), repoRoot, input.cwd)
if (changed.length === 0) allow()

const read = (file) => {
  try {
    return readFileSync(join(projectRoot(), file), 'utf8')
  } catch {
    return ''
  }
}

/**
 * Whether a backticked path reference resolves to something on disk.
 *
 * Tried against every ancestor of the referring file, not only the repo root: comments
 * legitimately write a path relative to the feature they sit in
 * (`contract/dashboard/index.ts` from inside `src/features/analytics/`), and resolving only
 * from the root reads every one of those as a lie. Permissive on purpose — this branch of
 * the gate blocks outright, so it must be right, not merely strict.
 */
const resolvesPath = (reference, fromFile) => {
  const bare = reference.replace(/^\.\//, '').replace(/^@\//, 'src/')
  const bases = []
  for (let directory = dirname(fromFile); directory && directory !== '.'; directory = dirname(directory)) {
    bases.push(directory)
  }
  bases.push('.')
  // `..` is resolved, not rejected: comments legitimately write `../shared/thing`,
  // and this branch blocks with no disposition offered, so a false positive here is
  // a hard stop. What is rejected is a resolved path that leaves the repo — both a
  // traversal sink for an untrusted comment, and a correctness bug, since a chance
  // hit outside would clear a comment this gate should be calling a lie.
  const root = resolve(projectRoot())
  const inside = (candidate) => {
    const target = resolve(root, candidate)
    return (target === root || target.startsWith(root + sep)) && existsSync(target)
  }
  return bases.some((base) => [bare, `${bare}/index.ts`, `${bare}/index.tsx`].some((c) => inside(join(base, c))))
}

/** Whether a unit has a test beside it, or a cross-cutting one in its parent folder. */
const hasTestNear = (file) => {
  const directory = dirname(file)
  const parent = dirname(directory)
  return [directory, parent].some((where) => {
    try {
      return readdirSync(join(projectRoot(), where)).some((name) => /\.test\.tsx?$/.test(name))
    } catch {
      return false
    }
  })
}

/** A comment naming something this change removed, or an unresolvable path. Blocks on its own. */
const lying = changed.flatMap((file) => {
  const source = read(file)
  if (!source) return []
  return staleCommentsIn(file, source, undefined, (reference) => resolvesPath(reference, file)).map((finding) => ({
    file,
    ...finding,
  }))
})

if (lying.length > 0) {
  emit({
    decision: 'block',
    reason: [
      'A comment added by this turn names something that is not there.',
      '',
      ...capped(lying.map((finding) => `  ${finding.file}:${finding.line} — \`${finding.quoted}\` ${finding.why}`)),
      '',
      'An unnecessary comment is noise; an actively wrong one is a Must Fix, because it will mislead',
      'whoever reads it next. A blanket rename does this silently: comments keep naming the old symbol,',
      'and a moved module leaves comments pointing at a deleted path. Both are this check.',
      '',
      'Fix the comment or delete it. If the name is genuinely correct and defined elsewhere, say so',
      'and re-finish.',
    ].join('\n'),
  })
}

const found = changed.flatMap((file) => {
  const source = read(file)
  if (!source) return []
  return candidatesIn(file, source, undefined).map((candidate) => ({ file, ...candidate }))
})
// Cap the report so the gate stays answerable. A turn that raises more than this
// has bigger problems than a checklist, and an unanswerable gate gets bypassed.
const CANDIDATE_CAP = 12
const candidates = found.slice(0, CANDIDATE_CAP)

/**
 * New exported logic with no colocated test.
 *
 * Reported alongside the candidates rather than as its own block, and phrased as
 * the skill demands: not a coverage number — which it calls a self-fulfilling
 * prophecy and "never what's important" — but which of the four reasons untested
 * code resists testing applies here.
 */
const untested = changed.flatMap((file) => {
  const source = read(file)
  if (!source) return []
  return untestedExports(file, source, hasTestNear).map((finding) => ({ file, ...finding }))
})

if (candidates.length === 0 && untested.length === 0) allow()

// Read above, for the repo lookup: with neither a transcript nor a final message
// there is no evidence to judge, and blocking on that fires on every turn.
if (!transcript && !input.last_assistant_message) allow()

const said = `${withoutHookFeedback(transcript)}\n${input.last_assistant_message ?? ''}`
const verified = candidates.length === 0 ? { ok: true } : verifyCleanCode(said, candidates)

const untestedUnexplained = untested.filter(
  (finding) =>
    !new RegExp(
      `${finding.exports[0]}[^\\n]{0,200}(clarity|cohesion|concise|dependency chain|humble object|test)`,
      'i'
    ).test(said)
)

if (verified.ok && untestedUnexplained.length === 0) allow()

emit({
  decision: 'block',
  reason: [
    // Only the sections that actually have something to say. Rendering the candidate
    // block whenever candidates exist crashed the hook when the dispositions passed and
    // only the untested-exports branch fired. A crash was then non-blocking, so it waved
    // every turn through. It now blocks once (see scripts/hook-io.mjs), which is loud but
    // still costs a turn, so this stays.
    verified.ok ? null : 'Clean Code candidates in this diff have no disposition.',
    verified.ok ? null : '',
    ...(verified.ok
      ? []
      : [
          ...candidates.map(
            (candidate) => `  ${candidate.file}:${candidate.line} [${candidate.principle}] ${candidate.ask}`
          ),
          found.length > CANDIDATE_CAP
            ? `  and ${found.length - CANDIDATE_CAP} more past the cap of ${CANDIDATE_CAP}, not listed and not checked`
            : null,
          '',
          verified.reason && !verified.reason.startsWith('no CLEAN CODE') ? `  ${verified.reason}` : null,
          '',
          'Each of these is a *candidate*, not a verdict. The book itself accepts most of these shapes',
          'in the right place — `stack.pop()` breaks CQS deliberately, a `switch` at a boundary is fine,',
          'a long function can beat two entangled ones, and splitting one early-exit loop into two full',
          "scans measurably cost 3-4x in the book's own worked example. So dispose of each with the",
          'principle it turns on and a verdict. A reasoned `keeping` passes exactly as a `fixed` does;',
          'a bare one does not.',
          '',
          cleanCodeTemplate(candidates),
          '',
          'Verdicts: `fixed` needs no reason. `keeping` and `n/a` need one — that is the whole',
          'difference between a judgment and a shrug.',
        ].filter((line) => line !== null)),
    ...(untestedUnexplained.length > 0
      ? [
          '',
          'New exported logic with no colocated test:',
          '',
          ...capped(untestedUnexplained.map((finding) => `  ${finding.file} exports ${finding.exports.join(', ')}`)),
          '',
          'Not a coverage number — the skill is explicit that a coverage mandate is a self-fulfilling',
          'prophecy and that the number is never what matters. The question is what makes this hard to',
          'test, which the book narrows to four things: it lacks clarity, lacks cohesion, lacks',
          'conciseness, or has a dependency chain a test would have to reshape the code to inject.',
          'Add the test, or name which of those four applies and fix that instead. If the surface is',
          'genuinely untestable (a hardware or vendor boundary), say so and keep it thin — the Humble',
          'Object pattern — so the logic around it is not dragged down with it.',
        ]
      : []),
    '',
    'If a file is generated, vendored, or otherwise not authored here, say so and re-finish.',
  ]
    .filter((line) => line !== null)
    .join('\n'),
})
