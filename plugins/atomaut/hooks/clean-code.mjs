/**
 * Clean Code detectors and the CLEAN CODE report contract.
 *
 * Encodes the `clean-code-review` skill — Robert C. Martin's *Clean Code, 2nd
 * Edition* — as a gate rather than a review that has to be asked for.
 *
 * ## The design problem this file solves
 *
 * That skill is explicitly anti-dogma. Its own rubric file forbids most of what a
 * naive linter would do: do not flag every argument list over three, do not demand
 * decomposition past the point of clarity, do not manufacture findings, and do not
 * flag a deviation the book itself documents and accepts (`stack.pop()`'s CQS
 * violation, a `switch` buried once at a boundary, Go-style error returns). The
 * book ships an appendix in which a critic debates the author *about over-applying
 * these very heuristics*, and records a case where the drive to make methods tiny
 * caused a measured 3-4x performance regression.
 *
 * So a hook that blocks on thresholds would violate the skill it is meant to
 * enforce. What follows instead is this shape: do not ask "did you review this?", because yes is free. Raise the
 * candidates a diff can be read for, and require a **disposition** for each — a
 * named principle and a verdict. The gate checks the *shape* of that disposition,
 * never whether the judgment was right, and a reasoned `keeping` passes exactly as
 * a `fixed` does. Refusing a bare dismissal while accepting a reasoned one is the
 * whole trick: it is what makes the gate compatible with a book that says "an empty
 * tier is a legitimate outcome".
 *
 * Every detector below therefore reports a *candidate*, phrased as the question the
 * book would ask, and every one names the principle so the disposition can cite it.
 *
 * ## What is deliberately NOT a detector
 *
 * Some of the skill is judgment a diff cannot carry, so it is injected as guidance
 * by `clean-code-context.mjs` instead of gated here. That split is written down in
 * `README.md` under "Clean Code: principle to mechanism", so nothing is silently
 * dropped — a principle is either detected, injected, or explicitly listed as
 * neither with the reason.
 */
import { baseRange, changedPathsMatching, git } from '../scripts/repo.mjs'

/**
 * Source we hold to these principles. Tests included — the skill is explicit that
 * test code has its own cleanliness standard, not a lower bar.
 *
 * Unanchored: a monorepo path is `packages/<package>/src/...`, and anchoring made
 * the gate skip every such repo in silence.
 */
const SOURCE = /(^|\/)src\/.*\.(ts|tsx)$/
/** Generated artefacts are not authored, so their shape is not a finding. */
const GENERATED = /(^|\/)src\/gen\//

export function isCleanCodeSource(repoRelativePath) {
  return SOURCE.test(repoRelativePath) && !GENERATED.test(repoRelativePath)
}

/** Changed source files, across the working tree, the index, and this branch's commits. */
export function changedSourcePaths(baseRef) {
  return changedPathsMatching(isCleanCodeSource, baseRef)
}

/**
 * Added lines for a file, each with the line number it lands on.
 *
 * Only added lines are inspected. Pre-existing shape elsewhere is not this gate's
 * business: it holds new code to the standard, it does not demand a migration —
 * the Boy Scout Rule, not a rewrite.
 *
 * Diffed from the default branch's merge base to the working tree, so committed,
 * staged and unstaged changes are all seen.
 */
export function addedLines(file, baseRef) {
  const base = baseRange(baseRef)
  const diff = git(['diff', base, '--unified=0', '--', file])
  const lines = []
  let cursor = 0
  for (const raw of diff.split('\n')) {
    const hunk = /^@@ -\d+(?:,\d+)? \+(\d+)/.exec(raw)
    if (hunk) {
      cursor = Number(hunk[1])
      continue
    }
    if (raw.startsWith('+++')) continue
    if (raw.startsWith('+')) {
      lines.push({ number: cursor, text: raw.slice(1) })
      cursor += 1
    }
  }
  return lines
}

/**
 * The file as it was at the base, or '' when the change created it. `<rev>:./<file>` is relative to
 * the pinned root; `<rev>:<file>` would be relative to the top of the repo, which in a monorepo app
 * is a different file or none.
 */
export function baseSource(file, baseRef) {
  const base = baseRange(baseRef)
  // The tree says whether the base has the file. Only that "no" is ''. A blob that cannot be read,
  // such as one a partial clone has not fetched, is an error, not a created file.
  if (!git(['ls-tree', '--name-only', base, '--', file]).trim()) return ''
  return git(['show', `${base}:./${file}`])
}

/**
 * The book's vocabulary. A disposition must cite one of these.
 *
 * The skill is firm that "a finding with no traceable principle behind it is not a
 * Clean Code finding — it's a personal style preference". Validating the citation
 * against a closed list is what stops a disposition being a shrug with a
 * plausible-sounding noun in it.
 */
export const PRINCIPLES = [
  // Naming, Comments, Formatting
  'meaningful names',
  'one word per concept',
  'primitive obsession',
  'gratuitous context',
  'good comment',
  'bad comment',
  'redundant comment',
  'mandated comment',
  'noise comment',
  'stale comment',
  'lying comment',
  'commented-out code',
  'todo comment',
  'explanation of intent',
  'warning of consequences',
  'amplification',
  'informative comment',
  'stepdown rule',
  'vertical formatting',
  'horizontal formatting',
  // Functions
  'one thing',
  'one level of abstraction',
  'small functions',
  'arguments',
  'flag argument',
  'output argument',
  'command query separation',
  'cqs',
  'error handling',
  'switch statement',
  'pinch',
  'pure',
  'insulated',
  'nameable',
  'contextual',
  'homogenous',
  // Objects, data, classes
  'objects vs data structures',
  'law of demeter',
  'trainwreck',
  'hybrid',
  'feature envy',
  'hidden responsibility',
  'clean class',
  // SOLID and design
  'srp',
  'single responsibility',
  'accidental duplication',
  'ocp',
  'open closed',
  'lsp',
  'liskov',
  'isp',
  'interface segregation',
  'dip',
  'dependency inversion',
  'component cohesion',
  'rep',
  'ccp',
  'crp',
  'common closure',
  'common reuse',
  'clarity',
  'confirmability',
  'conciseness',
  'cohesion',
  'four cs',
  'main sequence',
  // Architecture and boundaries
  'dependency rule',
  'clean architecture',
  'boundary',
  'wrapping third-party code',
  'learning test',
  'boundary test',
  'rigid',
  'rigidity',
  'fragile',
  'fragility',
  'immobile',
  'immobility',
  'humble object',
  // Testing
  'first',
  'fast',
  'isolated',
  'repeatable',
  'self-validating',
  'timely',
  'arrange-act-assert',
  'single act rule',
  'clean tests',
  'coupling tests to production code',
  'mutation testing',
  'acceptance test',
  // Concurrency
  'concurrency',
  'srp for concurrency',
  'limit the scope of data',
  'copies of data',
  'thread independence',
  'producer-consumer',
  'readers-writers',
  'dining philosophers',
  'deadlock',
  'livelock',
  'starvation',
  'stale data',
  // Judgment
  'no duplication',
  'reveals intent',
  'minimises elements',
  'yagni',
  'boy scout rule',
  'viscosity',
  'make it work then make it right',
]

const PRINCIPLE_SET = new Set(PRINCIPLES)

/**
 * Strips a body down so brace counting is not confused by braces in strings or comments.
 *
 * Every replacement must preserve the newline count. Collapsing a four-line JSDoc block to
 * a single space shifted every line number after it — a signature on line 6 was reported as
 * line 3 — and because the gate matches dispositions *by line*, a correct disposition citing
 * the real line could never match. That makes the gate unsatisfiable, which is worse than
 * absent: it gets switched off.
 */
export function stripComments(text) {
  return text
    .replaceAll(/\/\*[\s\S]*?\*\//g, (block) => block.replaceAll(/[^\n]/g, ' '))
    .replaceAll(/\/\/[^\n]*/g, ' ')
    .replaceAll(/`(?:\\.|[^`\\])*`/g, '``')
    .replaceAll(/'(?:\\.|[^'\\])*'/g, "''")
    .replaceAll(/"(?:\\.|[^"\\])*"/g, '""')
}

/**
 * Functions in a file, with their body extent and nesting depth.
 *
 * Brace-counting rather than a parser, deliberately: these hooks are
 * dependency-free so they can be dropped into any repo without an install step. It
 * costs accuracy on exotic formatting, which is acceptable because every finding is
 * a candidate for a human to dispose of, never an assertion.
 */
export function functionsIn(source) {
  const clean = stripComments(source)
  const lines = clean.split('\n')
  const found = []
  const SIGNATURE =
    /(?:^|\s)(?:export\s+)?(?:default\s+)?(?:async\s+)?function\s+([A-Za-z_$][\w$]*)|(?:const|let)\s+([A-Za-z_$][\w$]*)\s*(?::[^=]*)?=\s*(?:async\s*)?\(/

  for (const [index, line] of lines.entries()) {
    const match = SIGNATURE.exec(line)
    if (!match) continue
    const name = match[1] ?? match[2]
    let depth = 0
    let started = false
    let maxDepth = 0
    let end = index
    for (let cursor = index; cursor < lines.length; cursor += 1) {
      // A brace-less arrow (`const isEmpty = (x) => x.length === 0`) never opens a
      // body, so without this the scan runs on and adopts the *next* function's
      // braces as its own — reporting a one-line arrow as long and deeply nested,
      // and raising candidates against line numbers that belong to other code.
      if (cursor > index && !started && SIGNATURE.test(lines[cursor])) break
      for (const character of lines[cursor]) {
        if (character === '{') {
          depth += 1
          started = true
          maxDepth = Math.max(maxDepth, depth)
        } else if (character === '}') depth -= 1
      }
      end = cursor
      if (started && depth <= 0) break
    }
    // No body was ever opened: an expression-bodied arrow is its signature line.
    // Multi-line parameter lists still reach their brace, because a continuation
    // line is not itself a signature.
    if (!started) {
      end = index
      maxDepth = 0
    }
    found.push({ name, start: index + 1, end: end + 1, length: end - index + 1, maxDepth })
  }
  return found
}

/** Declared parameters of the signature starting at `line`, ignoring destructured props objects. */
function parameterCount(source, lineNumber) {
  const lines = source.split('\n')
  const text = lines.slice(lineNumber - 1, lineNumber + 6).join('\n')
  const open = text.indexOf('(')
  if (open === -1) return 0
  let depth = 0
  let end = -1
  for (let index = open; index < text.length; index += 1) {
    if ('([{'.includes(text[index])) depth += 1
    else if (')]}'.includes(text[index])) {
      depth -= 1
      if (depth === 0) {
        end = index
        break
      }
    }
  }
  if (end === -1) return 0
  const inner = text.slice(open + 1, end).trim()
  if (!inner) return 0
  // A single destructured object is one cohesive argument, which is the book's own
  // recommended fix for too many parameters — not an instance of the problem.
  if (inner.startsWith('{')) return 1
  let split = 0
  let nest = 0
  for (const character of inner) {
    if ('([{<'.includes(character)) nest += 1
    else if (')]}>'.includes(character)) nest -= 1
    else if (character === ',' && nest === 0) split += 1
  }
  return split + 1
}

/** Thresholds. Generous on purpose: a candidate should be worth a human's attention. */
const LONG_FUNCTION_LINES = 45
const DEEP_NESTING = 4
const MANY_ARGUMENTS = 4
const DUPLICATE_RUN_LINES = 6

const COMMENT_LINE = /^\s*(\/\/|\/\*|\*|\{\s*\/\*)/

/**
 * A one-line docblock whose words are the declaration's words.
 *
 * The book names this twice: "Redundancy and Imprecision" (the variable name says
 * more than the comment) and "Mandated Comments" (a rule that every function carry
 * a Javadoc "just clutter up the code"). Both are about a header that restates the
 * signature, which is what a comment sweep produces when the target is a count
 * rather than the reader.
 */
const MANDATED_HEADER = /^\s*\/\*\*\s*(.+?)\s*\*\/\s*$/

const CANDIDATE_RULES = [
  {
    id: 'flag-argument',
    principle: 'flag argument',
    // "Boolean flag arguments are close to always worth flagging" — the function is
    // doing two things gated by the flag, which is a One-Thing violation, and the
    // call site reads as `getMonths(false)` telling the reader nothing.
    test: (line) => /\b\w+\s*:\s*boolean\s*[,)]/.test(line) && !/^\s*(\/\/|\*)/.test(line),
    ask: 'a boolean parameter gates behaviour — two named functions, or a genuine property setter?',
  },
  {
    id: 'todo-comment',
    principle: 'todo comment',
    test: (line) => /(^|\s)(\/\/|\*)\s*(TODO|FIXME|HACK|XXX)\b/i.test(line),
    ask: 'a TODO checked into the codebase — do it, delete it, or track it in the backlog',
  },
  {
    id: 'jsx-comment',
    principle: 'bad comment',
    // In markup the reader cannot skip it, and it usually explains a name that
    // could have explained itself. A doc comment above the component is not this.
    test: (line) => /^\s*\{\s*\/\*/.test(line),
    ask: 'a comment inside the markup — can the element, a named constant, or an extracted component say it instead?',
  },
  {
    id: 'commented-out-code',
    principle: 'commented-out code',
    test: (line) =>
      /^\s*\/\/\s*(const|let|var|return|if\s*\(|for\s*\(|while\s*\(|import\s|export\s|await\s|function\s|\w+\s*\()/.test(
        line
      ) && !/eslint-disable|@ts-|prettier-ignore/.test(line),
    ask: 'commented-out code — source control already remembers it',
  },
  {
    id: 'magic-number',
    principle: 'homogenous',
    // The Chirality example: an unnamed magic value costs the reader more than a
    // named constant costs the machine.
    test: (line) =>
      /[<>=!]==?\s*-?\d{2,}\b/.test(line) &&
      !/^\s*(\/\/|\*)/.test(line) &&
      !/\b(status|code|length|index|port|timeout|ms|width|height|z)\b/i.test(line),
    ask: 'a bare numeric literal in a comparison — name it, or say why the number is self-evident here',
  },
  {
    id: 'trainwreck',
    principle: 'law of demeter',
    // Deliberately a candidate: whether this is a Demeter violation depends on
    // whether the chain runs through objects or data structures, and a field-access
    // chain on a DTO is not a finding at all.
    test: (line) => /\w+\([^)]*\)\s*\.\s*\w+\([^)]*\)\s*\.\s*\w+\(/.test(line),
    ask: 'a call chain three deep — objects (tell the other guy) or a data structure (Demeter does not apply)?',
  },
  {
    id: 'cqs',
    principle: 'command query separation',
    // Also a candidate: the book violates CQS deliberately for `stack.pop()` and
    // explains why, so the question is whether this is that kind of tradeoff.
    // The colon has to be the RETURN annotation, after the parameter list closes.
    // Matching any colon on the line made every typed parameter a hybrid:
    // `const deleteLink = async (key: string) => {` scored on `key: string`.
    // An un-annotated arrow is not matched at all, because the line does not say.
    test: (line) =>
      /\b(?:function\s+|const\s+)(?:set|update|save|write|add|remove|delete)[A-Z]\w*\s*(?:=\s*(?:async\s+)?)?\([^()]*\)\s*:\s*(?!\s*(?:void\b|Promise<void>))/.test(
        line
      ),
    ask: 'a command that also answers a question — deliberate, like stack.pop(), or an accidental hybrid?',
  },
  {
    id: 'shared-mutable-module-state',
    principle: 'limit the scope of data',
    // "A shared mutable structure reachable from several modules is a Must Fix even
    // with no observed bug, because the next writer is the defect."
    test: (line) =>
      /^(?:export\s+)?(?:const|let)\s+\w+\s*(?::[^=]*)?=\s*new\s+(Map|Set|WeakMap|WeakSet)\b/.test(line) ||
      /^(?:export\s+)?let\s+\w+\s*(?::[^=]*)?=/.test(line),
    ask: 'mutable state at module scope — who else can write it, and is that scope as narrow as it can be?',
  },
]

/** Synonym sets for the one-word-per-concept check. */
const LEXICON = [
  ['get', 'fetch', 'retrieve', 'load', 'read'],
  ['delete', 'remove', 'destroy', 'drop'],
  ['create', 'make', 'build', 'construct'],
  ['update', 'modify', 'change', 'edit'],
]

/**
 * A name declared with `const`, `let`, `var` or `function`, or called as a plain function.
 *
 * Not a member, an object key or a type field: `cache.get(key)` is the Map's word and
 * `{ fetch: boolean }` is a field's, and an earlier `[(=:]` lookahead counted both.
 */
const IDENTIFIER = /(?<=\b(?:const|let|var|function)\s+)[a-z][A-Za-z0-9]*|(?<![\w$.])[a-z][A-Za-z0-9]*(?=\s*\()/g

/**
 * The first camelCase word of every identifier in `text`.
 *
 * The first word, not a prefix: `loading`, `dropdown` and `editor` are not `load`,
 * `drop` and `edit`, and a prefix test counted them as a second word for one concept.
 * Strings and comments are stripped first, so `'page-load'` is not a `load`.
 */
function conceptWords(text) {
  return (stripComments(text).match(IDENTIFIER) ?? []).map((name) =>
    name.replace(/([a-z\d])([A-Z])/, '$1 $2').split(' ')[0].toLowerCase()
  )
}

/**
 * Pairs each function with the same-named function in the base, the nth with the nth.
 *
 * By name, not position: the change moves everything below it, and a function it did
 * not touch still has to find its old self. A name that occurs a different number of
 * times than at the base is left unpaired, which judges it as new. Pairing it anyway
 * let a new long `render` added above an old one take the old one's length and hide.
 */
function baseTwins(functions, baseFunctions) {
  const named = (list, name) => list.filter((fn) => fn.name === name)
  return new Map(
    functions.map((fn) => {
      const now = named(functions, fn.name)
      const was = named(baseFunctions, fn.name)
      return [fn, now.length === was.length ? was[now.indexOf(fn)] : undefined]
    })
  )
}

/** True for a new function, or one the change made bigger by this measure. */
function grew(now, was) {
  return was === undefined || now > was
}

/** Vague names the book names outright, plus the ones codebases often reach for. */
const VAGUE_NAME = /\b(?:const|let|function)\s+(data|info|manager|helper|processor|handler|thing|stuff|temp|obj|item)\b/

/**
 * Whether a docblock's words are already the declaration's words.
 *
 * Compared on significant words rather than as substrings, so `/** The name. *\/`
 * over `name` is caught while a header carrying anything the signature does not is
 * left alone. Words under four characters are dropped: they are articles and
 * prepositions, and matching on them would flag every header containing "the".
 */
function restatesDeclaration(comment, declaration) {
  const words = (text) =>
    new Set(
      text
        // camelCase and PascalCase first: `userName` has to read as two words, or
        // `/** The user name. *\/` over `userName` is not recognised as a restatement.
        .replaceAll(/([a-z\d])([A-Z])/g, '$1 $2')
        .toLowerCase()
        .split(/[^a-z]+/)
        .filter((word) => word.length >= 4)
    )
  const said = words(comment)
  if (said.size === 0) return false
  const declared = words(declaration)
  return [...said].every((word) => declared.has(word))
}

/**
 * One word per concept, raised on the added line that brings in the second word.
 *
 * Anchoring on the first added line put the flag on an import. Words the base
 * already had both of are not this change's doing, so they raise nothing. A word
 * the change removed from the base does not count, or a rename from `get` to
 * `fetch` would read as using both.
 */
function lexiconCandidates(added, source, base) {
  const now = new Set(conceptWords(source))
  const kept = conceptWords(base).filter((word) => now.has(word))
  const candidates = []
  for (const set of LEXICON) {
    const seen = new Set(set.filter((word) => kept.includes(word)))
    let anchor
    for (const { number, text } of added) {
      if (COMMENT_LINE.test(text)) continue
      const brought = conceptWords(text).filter((word) => set.includes(word) && !seen.has(word))
      for (const word of brought) seen.add(word)
      if (brought.length > 0 && seen.size > 1) {
        anchor = number
        break
      }
    }
    const used = set.filter((word) => now.has(word))
    if (anchor === undefined || used.length < 2) continue
    candidates.push({
      id: `lexicon:${used.join('-')}`,
      line: anchor,
      principle: 'one word per concept',
      ask: `this file uses ${used.map((word) => `\`${word}\``).join(' and ')} for what may be one concept — pick one, or say they differ`,
    })
  }
  return candidates
}

/**
 * Candidates for one file. Each is `{ id, line, principle, ask }`, plus `symbol`, the
 * function's name, on a candidate about one function.
 *
 * Ordered by how mechanically certain the detector is, so the report reads with the
 * least arguable items first.
 */
export function candidatesIn(file, source, baseRef) {
  const added = addedLines(file, baseRef)
  if (added.length === 0) return []
  const addedNumbers = new Set(added.map((line) => line.number))
  const candidates = []

  for (const { number, text } of added) {
    for (const rule of CANDIDATE_RULES) {
      if (rule.test(text)) candidates.push({ id: rule.id, line: number, principle: rule.principle, ask: rule.ask })
    }
    const vague = VAGUE_NAME.exec(text)
    if (vague) {
      candidates.push({
        id: 'vague-name',
        line: number,
        principle: 'meaningful names',
        ask: `\`${vague[1]}\` names a category, not a thing — what is it actually?`,
      })
    }
  }

  // Not a density ratio. Nothing in the book proposes one, and a percentage asks
  // the wrong question: it counts comments rather than reading them. What it does
  // name is the header that restates its own declaration, so that is what is
  // tested — the comment's words against the signature's words, one line at a time.
  for (const [index, { number, text }] of added.entries()) {
    const header = MANDATED_HEADER.exec(text)
    if (!header) continue
    const declaration = added[index + 1]?.text ?? ''
    if (!restatesDeclaration(header[1], declaration)) continue
    candidates.push({
      id: 'mandated-comment',
      line: number,
      principle: 'mandated comment',
      ask: `\`${header[1]}\` says what the next line already says — delete it, or say something the signature cannot`,
    })
  }

  // Structural checks run over the whole file, but are only raised when the change
  // touched the function AND made it worse than its base twin. Touching is not
  // enough: one option value changed inside a 57-line hook raised the hook's length,
  // and the only honest answer was "keeping: this change did not make it long".
  const base = baseSource(file, baseRef)
  const functions = functionsIn(source)
  const twins = baseTwins(functions, functionsIn(base))
  for (const fn of functions) {
    const touched = [...addedNumbers].some((number) => number >= fn.start && number <= fn.end)
    if (!touched) continue
    const was = twins.get(fn)
    if (fn.length > LONG_FUNCTION_LINES && grew(fn.length, was?.length)) {
      candidates.push({
        id: `long-function:${fn.name}`,
        line: fn.start,
        symbol: fn.name,
        principle: 'one level of abstraction',
        ask: `\`${fn.name}\` is ${fn.length} lines — do its statements sit at one level below its name? (Splitting can hurt: check it would not turn one early-exit pass into two full scans.)`,
      })
    }
    if (fn.maxDepth > DEEP_NESTING && grew(fn.maxDepth, was?.maxDepth)) {
      candidates.push({
        id: `deep-nesting:${fn.name}`,
        line: fn.start,
        symbol: fn.name,
        principle: 'one thing',
        ask: `\`${fn.name}\` nests ${fn.maxDepth} deep — extract a named predicate or an early return?`,
      })
    }
    const parameters = parameterCount(source, fn.start)
    if (parameters >= MANY_ARGUMENTS && grew(parameters, was ? parameterCount(base, was.start) : undefined)) {
      candidates.push({
        id: `arguments:${fn.name}`,
        line: fn.start,
        symbol: fn.name,
        principle: 'arguments',
        ask: `\`${fn.name}\` takes ${parameters} arguments — if they are cohesive enough to pass together, why are they not an object? (A heuristic, not a rule.)`,
      })
    }
  }

  candidates.push(...lexiconCandidates(added, source, base))

  // Duplicated runs added in more than one place.
  //
  // Overlapping windows describe one duplication, so only the first is reported: a sliding
  // window over a 7-line repeat otherwise raises it at lines 2/12 *and* 3/13, and the person
  // disposes of the same finding twice. A padded report is the thing the skill warns against
  // — "do not manufacture findings to fill out every tier".
  const runs = new Map()
  const meaningful = added.filter(({ text }) => text.trim().length > 12 && !/^\s*[)}\]]/.test(text))
  for (let index = 0; index + DUPLICATE_RUN_LINES <= meaningful.length; index += 1) {
    const window = meaningful.slice(index, index + DUPLICATE_RUN_LINES)
    if (window.at(-1).number - window[0].number !== DUPLICATE_RUN_LINES - 1) continue
    const key = window.map(({ text }) => text.trim()).join('\n')
    runs.set(key, [...(runs.get(key) ?? []), window[0].number])
  }
  const reported = []
  for (const [, at] of runs) {
    if (at.length < 2) continue
    // A window whose start sits inside an already-reported run is the same duplication.
    if (reported.some((seen) => seen.some((line, index) => Math.abs(line - at[index]) < DUPLICATE_RUN_LINES))) continue
    reported.push(at)
    candidates.push({
      id: `duplication:${at.join('-')}`,
      line: at[0],
      principle: 'no duplication',
      ask: `${DUPLICATE_RUN_LINES} identical lines added at ${at.join(' and ')} — the same concept twice, or accidental similarity serving different actors?`,
    })
  }

  return candidates
}

/**
 * A comment that names something this change removed, or a file path that does not exist.
 *
 * The skill treats a lying comment as a Must Fix — it will actively mislead — and separates
 * that from a merely unnecessary one. This is the mechanically detectable part, and it is
 * deliberately narrow to two cases, both of which happened on this branch:
 *
 * 1. A backticked path that resolves to nothing. A moved module left three comments pointing
 *    at `instance.query.ts` after it became `utils/api/instance/`.
 * 2. A backticked symbol that this same diff **deleted** from the file while a comment kept
 *    naming it. An `anything` -> `optionalUnknown` rename rewrote eight comments into prose
 *    that named a symbol no longer there.
 *
 * The first version asked instead whether a symbol "appears anywhere else in this file", and
 * that produced **69 false positives across 105 known-good files** — because comments name
 * external symbols all the time (`useSuspenseQuery`, `throwOnError`, `hostnames`), and every
 * one of those reads as a lie to a within-file check. A gate that blocks outright cannot
 * afford that: it would make the repo unworkable, and an unworkable gate gets deleted.
 */
export function staleCommentsIn(file, source, baseRef, resolvesPath) {
  const diff = git(['diff', baseRange(baseRef), '--unified=0', '--', file])
  const removedText = diff
    .split('\n')
    .filter((line) => line.startsWith('-') && !line.startsWith('---'))
    .join('\n')

  const findings = []
  for (const { number, text } of addedLines(file, baseRef)) {
    if (!/^\s*(\/\/|\*|\/\*)/.test(text)) continue
    for (const [, quoted] of text.matchAll(/`([\w$./-]+)`/g)) {
      // Case 1: a path-shaped reference that does not resolve.
      if (/\.(?:tsx?|mjs|json|md|css)$/.test(quoted) || quoted.includes('/')) {
        if (resolvesPath && !resolvesPath(quoted)) {
          findings.push({ line: number, quoted, why: 'is a path that does not resolve from this repo' })
        }
        continue
      }
      // Case 2: a symbol this diff deleted, still named in a comment.
      //
      // Tested against the source with comments stripped, because otherwise the comment
      // under inspection satisfies its own check — `widen` is "still present" precisely
      // because the stale comment is the thing naming it. The question is whether the
      // symbol survives in the *code*.
      if (quoted.length < 4) continue
      const word = new RegExp(`\\b${quoted.replaceAll(/[.*+?^${}()|[\]\\]/g, '\\$&')}\\b`)
      if (word.test(stripComments(removedText)) && !word.test(stripComments(source))) {
        findings.push({ line: number, quoted, why: 'names something this change removed' })
      }
    }
  }
  return findings
}

/**
 * New exported logic in a unit with no test anywhere near it.
 *
 * Phrased the way the skill demands: not "coverage is below X" — it calls a coverage mandate
 * a self-fulfilling prophecy and says the number is never what matters — but the question of
 * *why* this resists testing, which the book narrows to clarity, cohesion, conciseness, or a
 * dependency chain a test would have to reshape the code to inject.
 *
 * Only `index.*` modules count, because in this repo a unit is a folder with an index — which
 * is also what keeps deliberate test scaffolding out of it. Measured: the first version fired
 * on `panel-fixture.ts` and `query-fixture.ts`, which hold no assertions by design.
 *
 * A test in the same directory *or its parent* counts, because genuinely cross-cutting suites
 * live at the folder root here (`contract/degrade-semantics.test.ts`,
 * `queries/query-factories.test.ts`). Erring toward not nagging is right for a gate.
 */
export function untestedExports(file, source, hasTestNear) {
  if (/\.test\.tsx?$/.test(file)) return []
  if (!/\/index\.tsx?$/.test(file)) return []
  const exported = [...source.matchAll(/^export\s+(?:async\s+)?function\s+([A-Za-z_$][\w$]*)/gm)].map(
    (match) => match[1]
  )
  if (exported.length === 0) return []
  return hasTestNear(file) ? [] : [{ exports: exported }]
}

const REPORT_HEADER = /CLEAN CODE\b/g
const VERDICTS = new Set(['fixed', 'keeping', 'n/a'])

/**
 * One disposition line:
 *
 *   src/x/index.ts:42 flag argument — fixed: split into two named functions
 *   src/x/index.ts:42 flag argument — keeping: it is a property setter, not branching
 *
 * `keeping` and `n/a` require the reason clause, which is what lets a reasoned
 * rejection pass while a bare dismissal does not. The book's accepted tradeoffs are
 * all expressible as one.
 *
 * A function candidate may name its function after the principle, so the answer
 * still matches once the code above it moves:
 *
 *   src/x/index.ts:42 one level of abstraction (useThing) — keeping: reads top-down
 */
const DISPOSITION = /^[ \t>-]*(\S+?):(\d+)\s+(.+?)\s+[-—–]+\s+(fixed|keeping|n\/a)\s*:?\s*(.*)$/i

/** A principle, then an optional `(name)` saying which function it is about. */
const PRINCIPLE_AND_SYMBOL = /^(.*?)\s*(?:\(([^)]*)\))?$/

const MINIMUM_REASON_WORDS = 4

export function parseCleanCodeReport(rawText) {
  const text = rawText.replaceAll('\\n', '\n').replaceAll('\\"', '"')
  const headers = [...text.matchAll(REPORT_HEADER)]
  if (headers.length === 0) return null
  const dispositions = []
  for (const [index, header] of headers.entries()) {
    const start = header.index + header[0].length
    const end = index + 1 < headers.length ? headers[index + 1].index : text.length
    for (const raw of text.slice(start, end).split('\n')) {
      // Markdown habit wraps a path in backticks or bold. `src/x.ts:66` put a backtick
      // where the line number has to be followed by a space, and a correct answer
      // read as "has no disposition".
      const line = raw.replaceAll(/[`*]/g, '').trim()
      const match = DISPOSITION.exec(line)
      if (!match) continue
      const [, principle, symbol] = PRINCIPLE_AND_SYMBOL.exec(match[3].trim())
      dispositions.push({
        file: match[1],
        line: Number(match[2]),
        principle: principle.toLowerCase(),
        symbol: symbol?.trim(),
        verdict: match[4].toLowerCase(),
        reason: match[5].trim(),
      })
    }
  }
  return dispositions
}

/**
 * Whether a disposition answers this candidate.
 *
 * By line, or for a function candidate by its function name and principle. Line alone
 * broke on moved code: an edit above a function shifted its line, and the earlier,
 * correct answer stopped matching, so the gate asked the same question again.
 *
 * The name stands in for the line only when `byName` says it picks out this candidate
 * alone. Two long functions both called `render` were otherwise cleared by one answer.
 */
function answers(entry, candidate, byName) {
  if (!candidate.file.endsWith(entry.file.replace(/^.*?src\//, 'src/'))) return false
  if (entry.line === candidate.line) return true
  return byName && entry.symbol === candidate.symbol && entry.principle === candidate.principle
}

/**
 * Whether `text` disposes of every candidate.
 *
 * Checks shape only — that each candidate was addressed, cited a principle from the
 * book's vocabulary, and carried a verdict with a reason where one is required. It
 * never judges whether the call was correct, because that is the part a hook cannot
 * do and the part the skill insists is judgment.
 */
export function verifyCleanCode(text, candidates) {
  const dispositions = parseCleanCodeReport(text)
  if (!dispositions) return { ok: false, reason: 'no CLEAN CODE report' }

  const problems = []
  const namesOne = (candidate) =>
    candidate.symbol !== undefined &&
    candidates.filter(
      (other) =>
        other.file === candidate.file && other.symbol === candidate.symbol && other.principle === candidate.principle
    ).length === 1
  for (const candidate of candidates) {
    // Last, not first: a turn that reads this gate's own feedback and re-emits a
    // corrected disposition must be able to supersede the one it is correcting.
    // `find` pinned the earliest, so a bad citation could never be walked back
    // inside a session — the gate punished exactly the behaviour it asks for.
    const match = dispositions.findLast((entry) => answers(entry, candidate, namesOne(candidate)))
    if (!match) {
      problems.push(`${candidate.file}:${candidate.line} (${candidate.principle}) has no disposition`)
      continue
    }
    if (!PRINCIPLE_SET.has(match.principle)) {
      problems.push(
        `${match.file}:${match.line} cites "${match.principle}", which is not a Clean Code principle — a finding with no traceable principle is a style preference`
      )
      continue
    }
    if (!VERDICTS.has(match.verdict)) {
      problems.push(`${match.file}:${match.line} has no verdict (fixed | keeping | n/a)`)
      continue
    }
    if (match.verdict !== 'fixed' && match.reason.split(/\s+/).filter(Boolean).length < MINIMUM_REASON_WORDS) {
      problems.push(
        `${match.file}:${match.line} is "${match.verdict}" without a reason — a reasoned rejection passes, a bare one does not`
      )
    }
  }
  return problems.length === 0 ? { ok: true } : { ok: false, reason: problems.join('\n  ') }
}

/**
 * The template the gate hands over, one row per candidate it will check.
 *
 * Every row: the template once stopped at six while the verifier checked all of them,
 * so the seventh and eighth were "missing" with nothing that said they were asked for.
 */
export function cleanCodeTemplate(candidates) {
  return [
    '  CLEAN CODE',
    ...candidates.map(
      (candidate) =>
        `  ${candidate.file}:${candidate.line} ${candidate.principle}${candidate.symbol ? ` (${candidate.symbol})` : ''} — fixed|keeping|n/a: <why>`
    ),
  ].join('\n')
}
