/**
 * Which repo, and which files in it, a turn worked on: shared by the Clean Code hooks.
 *
 * Deliberately dependency-free and repo-agnostic.
 */
import { existsSync, readdirSync, statSync } from 'node:fs'
import { dirname, join } from 'node:path'

import { notice } from '../scripts/hook-io.mjs'
import { baseRange, git, projectRoot, setProjectRoot, uncommittedPaths } from '../scripts/repo.mjs'

/** The per-repo opt-in marker, relative to the repo root. A repo without it is never gated. */
export const OPT_IN_PATH = '.claude/clean-code-gate'

/**
 * The repo that owns `startPath`, found by walking up for the opt-in marker.
 *
 * `.claude/clean-code-gate` is the marker rather than `.git` because it is the **opt-in**: a repo without one has not adopted these hooks, and must not be
 * gated by them. That matters when the hooks are installed once at a multi-repo
 * workspace root, where they would otherwise start blocking turns in repos whose
 * teams never agreed to it. Returns null when nothing above `startPath` has one.
 */
export function findRepoRoot(startPath) {
  if (!startPath) return null
  // Start at the path itself only when it is a directory. A file that does not
  // exist yet (Write creating one) still has a real parent to climb from, so
  // this must not depend on the file being there.
  let directory = startPath
  try {
    if (!statSync(startPath).isDirectory()) directory = dirname(startPath)
  } catch {
    directory = dirname(startPath)
  }
  for (;;) {
    if (existsSync(join(directory, OPT_IN_PATH))) return directory
    const parent = dirname(directory)
    if (parent === directory) return null
    directory = parent
  }
}


/** Tools that change a file. A `Read` records a `file_path` and changes nothing. */
const MUTATING_TOOLS = new Set(['Edit', 'Write', 'MultiEdit', 'NotebookEdit'])

/** One-entry memo: several calls parse the same transcript, which reaches megabytes. */
let toolPathsMemo = { transcript: null, result: null }

/**
 * Every path this turn touched, split by whether the tool changed it, plus the
 * text of every shell command it ran.
 *
 * Read and Edit both record a `file_path`, so the path alone cannot say which
 * happened, and scanning for `"file_path"` treats a read as an edit. That is not
 * hypothetical: reading three files in a repo that had unrelated uncommitted work
 * made a gate report three failures against work the turn never touched.
 *
 * `commands` is the other half of the same problem. A heredoc, `sed -i` or a
 * `git apply` writes files no mutating tool ever sees, and under
 * bypass-permissions mode that is the encouraged way to change one. Keeping the
 * raw command text lets `turnTouched` recognise those writes by the path they
 * name, without this module pretending it can parse shell.
 *
 * `parsed` says whether any line was JSON at all. A transcript this cannot read
 * is not evidence that the turn wrote nothing, and callers have to tell those
 * apart.
 *
 * The transcript is JSONL and the tool name sits in the same `tool_use` block as
 * the input, so this parses rather than pattern-matches. A regex pairing a name
 * with the next `file_path` mispairs across block boundaries, which is the bug
 * rather than a style preference.
 */
export function toolPathsFromTranscript(transcript) {
  if (toolPathsMemo.transcript === transcript) return toolPathsMemo.result

  const edited = []
  const read = []
  const commands = []
  let parsed = false
  for (const line of transcript.split('\n')) {
    if (!line.trim()) continue
    let entry
    try {
      entry = JSON.parse(line)
    } catch {
      continue
    }
    parsed = true
    const content = entry?.message?.content
    if (!Array.isArray(content)) continue
    for (const block of content) {
      if (block?.type !== 'tool_use') continue
      if (block?.name === 'Bash' && typeof block?.input?.command === 'string') {
        commands.push(block.input.command)
        continue
      }
      const file = block?.input?.file_path
      if (typeof file !== 'string' || !file) continue
      if (MUTATING_TOOLS.has(block?.name)) edited.push(file)
      else read.push(file)
    }
  }

  const result = { edited, read, commands, parsed }
  toolPathsMemo = { transcript, result }
  return result
}

/** How Claude Code opens a transcript entry that carries a Stop hook's block reason. */
const HOOK_FEEDBACK_MARKER = 'Stop hook feedback'

/**
 * `transcript` without the entries where a Stop hook is the one talking.
 *
 * The gate looks for evidence by searching the transcript text, and a block's own
 * feedback is written into that transcript, including an empty disposition
 * template. Left in, the first block supplies the evidence for the second: the
 * template is parsed as if the turn had written it, and the gate then judges the
 * turn on its own words.
 *
 * Only entries whose message text starts with the hook's marker are dropped. A file
 * the turn read that quotes the marker is a `tool_result`, which has no such text.
 */
export function withoutHookFeedback(transcript) {
  const isFeedback = (line) => {
    if (!line.includes(HOOK_FEEDBACK_MARKER)) return false
    try {
      const content = JSON.parse(line)?.message?.content
      const text = Array.isArray(content) ? content.map((block) => block?.text ?? '').join('') : content
      return typeof text === 'string' && text.startsWith(HOOK_FEEDBACK_MARKER)
    } catch {
      return false
    }
  }
  return transcript
    .split('\n')
    .filter((line) => !isFeedback(line))
    .join('\n')
}

/**
 * Whether this turn wrote `repoRelativePath`, or named it in a shell command.
 *
 * Substring matching on command text is coarse, and coarse in the direction that
 * over-selects: a path a command only mentions counts as touched. That is the
 * safe error for a gate. The one it misses is a command that rewrites a file
 * without naming it, a repo-wide formatter say, which is the same gap
 * `resolveRepoRoot` already accepts for Bash-only edits.
 */
export function turnTouched(toolPaths, repoRelativePath, repoRoot) {
  const relative = repoRelativePath.replaceAll('\\', '/')
  const absolute = join(repoRoot, relative).replaceAll('\\', '/')
  const wrote = toolPaths.edited.some((path) => {
    const edited = path.replaceAll('\\', '/')
    return edited === absolute || edited.endsWith(`/${relative}`)
  })
  return wrote || toolPaths.commands.some((command) => command.includes(relative))
}

/**
 * `paths` reduced to the ones this turn touched.
 *
 * The diff behind `paths` runs from the merge base with `origin/HEAD` to the working
 * tree, which is the whole branch: every commit anyone landed on it, on any day, and
 * every edit not yet committed. That reach is deliberate, because it is what keeps
 * these gates alive once a turn commits its work. What it cannot do is tell this
 * turn's work from the branch's history, so a session whose only
 * connection to a repo is that its shell `cd`'d there inherits all of it. A status
 * report that ran `cd <repo> && gh pr list` was blocked twice over three
 * files from an already-merged branch, having written no application code at all.
 *
 * Returns `paths` unchanged for an unparsable transcript. That is not evidence the
 * turn wrote nothing, and a gate that cannot read its evidence has to keep the
 * behaviour it had rather than wave the turn through.
 *
 * A repo nominated by step 3 of `resolveRepoRoot` - an adopting repo found under
 * `cwd` - is narrowed by a wider test. Step 3 exists because the edits were made
 * through Bash and left no written path, so `turnTouched` alone would delete the
 * case it was written for. Such an edit is still in the working tree, though, so a
 * path also counts when it has uncommitted changes. What no longer counts is a path
 * that only sits in the branch's history: a workspace-root session that never opened
 * the repo used to inherit every finished commit on whatever branch it was left on.
 * Steps 1 and 2 use `turnTouched` alone: step 1 always carries a written path, and
 * step 2 nominates a repo the turn may never have written to at all.
 */
export function narrowToTurn(paths, toolPaths, repoRoot, cwd) {
  if (!toolPaths.parsed) return paths
  const nominatedByEditOrCwd =
    toolPaths.edited.some((path) => findRepoRoot(path) === repoRoot) || findRepoRoot(cwd) === repoRoot
  if (nominatedByEditOrCwd) return paths.filter((path) => turnTouched(toolPaths, path, repoRoot))
  const uncommitted = new Set(uncommittedPaths(repoRoot))
  return paths.filter((path) => uncommitted.has(path) || turnTouched(toolPaths, path, repoRoot))
}

/**
 * Immediate child directories of `directory` that have adopted these hooks.
 *
 * Immediate children only, and only adopting ones. Both bounds do the same two
 * jobs. Consent: a repo without the marker never agreed to be gated, so it is
 * never a candidate. Cost: a Stop hook has seconds, and an unbounded walk would
 * hand it repos whose `origin/HEAD` names a branch work never lands on, where the
 * default range is thousands of commits wide.
 */
export function adoptingReposUnder(directory) {
  if (!directory) return []
  try {
    return readdirSync(directory, { withFileTypes: true })
      .filter((entry) => entry.isDirectory())
      .map((entry) => join(directory, entry.name))
      .filter((candidate) => existsSync(join(candidate, OPT_IN_PATH)))
      .sort()
  } catch {
    return []
  }
}

/**
 * Whether `candidate` holds work this turn could have done.
 *
 * Uncommitted changes, or a branch file that a shell command names. Commits ahead of
 * the default branch are not work on their own: a finished branch sits there for days
 * after the work ends, and a session that never touched it would be gated on it.
 *
 * Only paths the calling gate checks count (`isRelevant`). `.find` in `resolveRepoRoot`
 * stops at the first repo this accepts, so a lockfile or a notes file in an earlier repo
 * would otherwise be picked, narrowed to nothing by the gate, and a later repo with real
 * work never reached. The filter is by path, not by diff: the gate's own later checks
 * read the diff.
 *
 * An unreadable transcript keeps the behaviour from before narrowing: any change, or any
 * branch commit, is work. `narrowToTurn` returns its paths unchanged in the same case.
 */
function hasTurnWork(candidate, toolPaths, isRelevant) {
  setProjectRoot(candidate)
  const sinceBase = git(['diff', '--name-only', '--relative', baseRange(), '--']).split('\n').filter(Boolean)
  if (!toolPaths.parsed) return sinceBase.length > 0 || git(['status', '--porcelain', '--', '.']).trim().length > 0
  if (uncommittedPaths(candidate).some(isRelevant)) return true
  return sinceBase.some((path) => isRelevant(path) && turnTouched(toolPaths, path, candidate))
}

/**
 * `hasTurnWork`, for one sibling of several. A sibling whose git fails is named in a notice and
 * skipped. Throwing would block the stop once, the retry would be allowed, and the repo holding the
 * real work, later in the list, would never be checked.
 */
function hasTurnWorkOrSaySo(candidate, toolPaths, isRelevant) {
  try {
    return hasTurnWork(candidate, toolPaths, isRelevant)
  } catch (error) {
    notice(`atomaut: skipped ${candidate}, because ${error?.message ?? error}`)
    return false
  }
}

/**
 * The repo this turn should be gated against.
 *
 * Three steps, and the order is the point.
 *
 * 1. The last repo this turn EDITED. Most recent first, because a turn can touch
 *    several and the last is the work being finished.
 * 2. The repo the session started in.
 * 3. An adopting repo directly under `cwd` that has work in it, meaning uncommitted
 *    changes or a branch file a shell command names, in a file `isRelevant` accepts
 *    (`hasTurnWork`). This is the case a workspace-root session hits: edits made
 *    through Bash leave no `file_path` at all, so steps 1 and 2 come up empty while
 *    there is real work to gate. `isRelevant` is the calling gate's own path filter.
 *    It is the only step that uses it, and it defaults to accepting every path.
 *
 * A repo this turn only READ is never nominated, at any step. Reading is not
 * evidence that a repo is the work being finished, and treating it as such is what
 * produced three gate failures against a branch the turn never touched. The cost
 * is a turn that reads a repo and then edits it only through Bash, which goes
 * ungated. That is the safer error: a gate reporting against someone else's
 * uncommitted work teaches people to ignore it.
 *
 * Returning null is a valid answer, not a failure. A repo without the opt-in marker
 * has not adopted these hooks and must not be gated by them, which is why this
 * never falls back to the enclosing git repo. Doing so would gate every repo in a
 * multi-repo workspace, the exact harm `findRepoRoot`'s marker exists to prevent.
 */
export function resolveRepoRoot(transcript, cwd, isRelevant = () => true) {
  const toolPaths = toolPathsFromTranscript(transcript)
  const { edited, read } = toolPaths

  const lastEdited = [...edited].reverse().map(findRepoRoot).find(Boolean)
  if (lastEdited) return lastEdited

  const started = findRepoRoot(cwd)
  if (started) return started

  const editedRoots = new Set(edited.map(findRepoRoot).filter(Boolean))
  const readOnlyRoots = new Set(read.map(findRepoRoot).filter((root) => root && !editedRoots.has(root)))

  const found = adoptingReposUnder(cwd)
    .filter((candidate) => !readOnlyRoots.has(candidate))
    .find((candidate) => hasTurnWorkOrSaySo(candidate, toolPaths, isRelevant))
  setProjectRoot(found ?? null)
  return found ?? null
}

/** Repo-relative, forward-slashed path for `file`, or '' if it is outside the repo. */
export function toRepoRelative(file) {
  if (!file) return ''
  const root = projectRoot().replaceAll('\\', '/').replace(/\/$/, '')
  const path = file.replaceAll('\\', '/')
  if (path.startsWith(root + '/')) return path.slice(root.length + 1)
  return path.startsWith('src/') ? path : ''
}
