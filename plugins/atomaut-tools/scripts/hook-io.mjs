/**
 * A hook's stdin and stdout, the notices it passes to the person, and what happens when the hook
 * itself fails.
 *
 * Imports nothing from this plugin, on purpose. Node links every static import before it runs any
 * of them, so a module that fails to load used to exit 1 before a handler existed, and Claude Code
 * reads exit 1 as a non-blocking error. Each hook imports only this module statically, calls
 * `readHookInput`, and loads everything else with `await import()`, so a load error reaches the
 * handler too.
 */
import { createHash } from 'node:crypto'
import { mkdirSync, readFileSync, writeFileSync, writeSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { basename, join } from 'node:path'

/**
 * How a hook fails when it cannot do its job: stdin that is not a JSON object, or an error nothing
 * caught.
 *
 * - `advisory` allows, and tells the person in a systemMessage. The hook only adds context.
 * - `guard` refuses with exit 2. A PreToolUse guard that cannot judge a command must not run it.
 * - `gate` is a Stop gate. An error blocks the stop with exit 2, and the retry, which carries
 *   `stop_hook_active`, is allowed before anything can throw again, so a bug costs one extra turn
 *   rather than a turn that never ends. Stdin it cannot parse allows with a systemMessage instead:
 *   without `stop_hook_active` the gate cannot tell a first stop from a retry, and blocking could loop.
 */
const FAILURE_MODES = new Set(['advisory', 'guard', 'gate'])

let sessionId

/**
 * Reads the hook's stdin JSON object. Arms the failure handling `mode` names first, so that stdin it
 * cannot parse, and any error after it, are handled the same way.
 */
export function readHookInput(mode) {
  if (!FAILURE_MODES.has(mode)) throw new Error(`readHookInput: unknown failure mode ${mode}`)
  const name = basename(process.argv[1] ?? 'hook', '.mjs')
  let input
  const fail = (error) => {
    const problem = `${name} failed: ${error?.message ?? error}`
    if (mode === 'advisory' || input?.stop_hook_active) emit({ systemMessage: `atomaut: ${problem}` })
    refuse(problem)
  }
  process.on('uncaughtException', fail)
  process.on('unhandledRejection', fail)
  try {
    input = JSON.parse(readFileSync(0, 'utf8'))
  } catch {
    input = undefined
  }
  if (input !== null && typeof input === 'object' && !Array.isArray(input)) {
    sessionId = typeof input.session_id === 'string' ? input.session_id : undefined
    return input
  }
  const problem = `${name} could not read its input, so it checked nothing`
  if (mode === 'guard') refuse(problem)
  emit({ systemMessage: `atomaut: ${problem}` })
}

/** Exits 2 with `problem` on stderr, which refuses a PreToolUse call or blocks a Stop. */
function refuse(problem) {
  writeAll(2, `atomaut: ${problem}. The hook failed: this says nothing about your work. Tell the person what it says.\n`)
  process.exit(2)
}

/** Message -> the repo it is about, or null for one that applies whatever is gated. */
const notices = new Map()
let focus = null

/**
 * Queues `message` for the person. A notice about `root` is shown only when `root` is the repo the
 * hook ends up working on, so a sibling that was only probed does not speak.
 */
export function notice(message, root = null) {
  notices.set(message, root)
}

/** The repo the hook is working on now. `setProjectRoot` keeps it current. */
export function focusNotices(root) {
  focus = root
}

/**
 * Notices due in this output. Each one is shown once per session: hooks run on every edit and
 * stop, as separate processes, and a notice repeated every time gets ignored.
 */
function dueNotices() {
  return [...notices]
    .filter(([, root]) => root === null || root === focus)
    .map(([message]) => message)
    .filter(firstTimeThisSession)
}

function firstTimeThisSession(message) {
  if (!sessionId) return true
  // getuid, not userInfo: userInfo throws for a uid with no passwd entry, as in some containers.
  const directory = join(tmpdir(), `atomaut-notices-${process.getuid?.() ?? 'user'}`)
  const marker = join(directory, createHash('sha256').update(`${sessionId}\n${message}`).digest('hex'))
  try {
    mkdirSync(directory, { recursive: true, mode: 0o700 })
    writeFileSync(marker, '', { flag: 'wx' })
    return true
  } catch (error) {
    // Already shown. Any other failure shows it again rather than hiding it.
    return error?.code !== 'EEXIST'
  }
}

/** How many lines of one list a block reason shows. */
export const LIST_CAP = 20

/**
 * `lines`, cut to `LIST_CAP` with a line saying how many were left out. A block reason is read by a
 * model that has to act on it, and a list of hundreds buries the instruction under it.
 */
export function capped(lines) {
  if (lines.length <= LIST_CAP) return lines
  return [...lines.slice(0, LIST_CAP), `  and ${lines.length - LIST_CAP} more, not listed`]
}

/** Emits a hook result and exits 0. Hooks communicate via JSON, not exit codes. */
export function emit(result) {
  const message = [result.systemMessage, ...dueNotices()].filter(Boolean).join('\n')
  writeAll(1, JSON.stringify(message ? { ...result, systemMessage: message } : result))
  process.exit(0)
}

const pause = new Int32Array(new SharedArrayBuffer(4))

/**
 * Writes all of `text` before returning. `process.stdout.write` to a pipe is asynchronous on macOS,
 * and a `process.exit` right after it cut a 500 KB block reason at 128 KB: invalid JSON, which
 * Claude Code ignores, so the stop was allowed.
 */
function writeAll(fd, text) {
  const buffer = Buffer.from(text)
  let offset = 0
  while (offset < buffer.length) {
    try {
      offset += writeSync(fd, buffer, offset)
    } catch (error) {
      if (error?.code !== 'EAGAIN') throw error
      Atomics.wait(pause, 0, 0, 5)
    }
  }
}
