/**
 * What the memory triage guard knows: when a `gh pr create` or a worktree removal should stop once,
 * so the author can triage the private memory notes at risk, and where it remembers that it stopped.
 *
 * The best moment to promote a note is when the PR opens, while the author still remembers why it
 * matters. A hook sees most routes to a PR: a skill, a subagent, or a
 * person's own command. A script that runs `gh pr create` inside itself is not seen. The guard
 * refuses once per repo and branch, then lets the retry through, so a run with no person to answer
 * costs one turn and never stalls. A scan that fails allows the command, and so does an error in
 * the hook, because a guard that blocks on its own error teaches people to bypass it.
 */
import { execFileSync } from 'node:child_process'
import { createHash } from 'node:crypto'
import { existsSync, mkdirSync, readFileSync, realpathSync, statSync, writeFileSync } from 'node:fs'
import { homedir } from 'node:os'
import { basename, dirname, join, resolve, sep } from 'node:path'
import { fileURLToPath } from 'node:url'
import { findGitRoot, gitProbe } from './repo.mjs'

const SKILL = 'atomaut-tools:tool-promote-memory'
const SCAN = fileURLToPath(
  new URL('../skills/tool-promote-memory/scripts/scan_notes.py', import.meta.url),
)
const SKIP_VARIABLE = 'ATOMAUT_SKIP_MEMORY_TRIAGE'

/** One deadline for every scan in a hook run, under the 20 seconds `hooks.json` gives the hook. */
const BUDGET_MS = 15_000
const startedAt = Date.now()

// -- Reading the command ------------------------------------------------------------------------

let scopeCounter = 0

/**
 * The statements of a shell command, each with the subshells it sits in, outermost first. Every
 * subshell has an id of its own, so two subshells at the same depth do not share a folder. Quoted
 * text and heredoc bodies are never split or searched, so `grep "x; gh pr create"` and a commit
 * message that mentions the command are not statements of their own. `(` opens a subshell and `)`
 * closes one. A `$(...)` stays inside its statement, so a `cd` with a substitution is not mistaken
 * for a plain `cd`, and its content is searched as statements one level deeper, so
 * `url=$(gh pr create)` is seen.
 */
function statementsOf(command) {
  const out = []
  let current = ''
  const stack = [0]
  let startScopes = [0]
  let quote = ''
  const heredocs = []
  const inner = []
  const flush = () => {
    if (current.trim()) out.push({ text: current.trim(), scopes: startScopes })
    out.push(...inner.splice(0))
    current = ''
    startScopes = [...stack]
  }
  for (let i = 0; i < command.length; i++) {
    const c = command[i]
    const next = command[i + 1]
    if (quote) {
      current += c
      if (c === '\\' && quote === '"' && next !== undefined) current += command[++i]
      else if (c === quote) quote = ''
      continue
    }
    if (c === '\\' && next !== undefined) {
      current += c + command[++i]
    } else if (c === '"' || c === "'") {
      quote = c
      current += c
    } else if (c === '<' && next === '<' && command[i + 2] !== '<') {
      const marker = command.slice(i).match(/^<<(-?)\s*(?:'([^']*)'|"([^"]*)"|(\w+))/)
      if (!marker) {
        current += c
        continue
      }
      heredocs.push({ strip: marker[1] === '-', word: marker[2] ?? marker[3] ?? marker[4] })
      current += marker[0]
      i += marker[0].length - 1
    } else if (c === '\n') {
      flush()
      for (const { strip, word } of heredocs.splice(0)) {
        const lines = command.slice(i + 1).split('\n')
        const end = lines.findIndex((line) => (strip ? line.replace(/^\t+/, '') : line) === word)
        const body = end === -1 ? lines : lines.slice(0, end + 1)
        i += body.join('\n').length + 1
      }
    } else if (c === ';' || c === '|' || (c === '&' && !'<>'.includes(command[i - 1]) && next !== '>')) {
      flush()
    } else if (c === '$' && next === '(') {
      let level = 0
      let end = i + 1
      for (; end < command.length; end++) {
        if (command[end] === '(') level++
        else if (command[end] === ')' && --level === 0) break
      }
      current += command.slice(i, end + 1)
      const scope = ++scopeCounter
      for (const statement of statementsOf(command.slice(i + 2, end))) {
        inner.push({ text: statement.text, scopes: [...stack, scope, ...statement.scopes.slice(1)] })
      }
      i = end
    } else if (c === '(') {
      flush()
      stack.push(++scopeCounter)
      startScopes = [...stack]
    } else if (c === ')') {
      flush()
      if (stack.length > 1) stack.pop()
      startScopes = [...stack]
    } else {
      current += c
    }
  }
  flush()
  return out
}

/** What may come before the command in a statement: `then`, a brace, `env`, `time`, `NAME=value`. */
const STATEMENT_START = String.raw`^\s*(?:(?:then|do|else|elif|if|while|until|!)\s+|\{\s*)*(?:(?:env|time|command|exec|nohup)\s+(?:-\S+\s+)*|[A-Za-z_]\w*=(?:"[^"]*"|'[^']*'|\S*)\s+)*`
const PR_CREATE = new RegExp(`${STATEMENT_START}gh\\s+pr\\s+create(?![\\w-])`)
const WORKTREE_REMOVE = new RegExp(
  `${STATEMENT_START}git\\s+(?<global>(?:-C\\s+(?:"[^"]*"|'[^']*'|[^\\s"']+)\\s+)*)worktree\\s+remove(?![\\w-])(?<rest>.*)$`,
  's',
)
const HELP = /(?:^|\s)(?:-h|--help)(?:\s|$)/
const CD = /^\s*(?:\{\s*)*(?:cd|pushd)(?![\w-])(?<rest>.*)$/s

/** True when the person asked to skip triage with `ATOMAUT_SKIP_MEMORY_TRIAGE=1` in front of this command. */
function skipsInFront(statement, program) {
  const prefix = statement.slice(0, statement.search(new RegExp(`\\b${program}\\b`)))
  return new RegExp(`(?:^|\\s)${SKIP_VARIABLE}=1(?:\\s|$)`).test(prefix)
}

/** `~`, `$HOME` and quotes resolved. `undefined` for what needs the shell: a variable, a substitution, a glob, `-`. */
function expandPath(text) {
  const home = homedir()
  const path = text
    .replace(/^(["'])(.*)\1$/, '$2')
    .replace(/^(?:~|\$HOME|\$\{HOME\})(?=\/|$)/, home)
  return path === '-' || /[$`*?[]/.test(path) ? undefined : path
}

/** The one folder a `cd` or `pushd` names, once redirections are dropped. `undefined` for anything else. */
function cdTarget(rest) {
  const bare = rest.replace(/\s+(?:\d*>>?|&>>?|\d*<)\s*\S+/g, '').trim()
  const word = bare.match(/^(?:--\s+)?("[^"]*"|'[^']*'|[^\s"';&|]+)$/)?.[1]
  return word === undefined ? undefined : expandPath(word)
}

/**
 * The folder statement `index` runs in: `cwd`, moved by each `cd` or `pushd` before it that is
 * still in effect. A `cd` has not run when the hook fires, so `cwd` alone is the folder from before
 * the command. A `cd` inside a subshell does not outlive it. `undefined` when any `cd` cannot be
 * read without the shell, because the guard never guesses a repo.
 */
function directoryOf(statements, index, cwd) {
  const folders = new Map()
  const at = (scopes) => {
    for (let i = scopes.length - 1; i >= 0; i--) if (folders.has(scopes[i])) return folders.get(scopes[i])
    return cwd
  }
  for (let i = 0; i < index; i++) {
    const { text, scopes } = statements[i]
    const move = text.match(CD)
    if (!move) continue
    const target = cdTarget(move.groups.rest)
    if (target === undefined) return undefined
    folders.set(scopes[scopes.length - 1], resolve(at(scopes), target))
  }
  const directory = at(statements[index].scopes)
  return existsSync(directory) ? directory : undefined
}

// -- Where it remembers -------------------------------------------------------------------------

const stateDirectory = () =>
  join(
    process.env.CLAUDE_PLUGIN_DATA || join(homedir(), '.claude', 'plugins', 'data', 'atomaut-tools-hey-proxie'),
    'memory-triage',
  )
const markerFile = (key) =>
  join(stateDirectory(), createHash('sha256').update(key).digest('hex').slice(0, 24))

/**
 * Records that the guard stopped this key, once. False when the marker is already there, which a
 * parallel call may have just written, and when it cannot be written. The caller allows the command
 * in both cases, because a retry would be refused again.
 */
function claim(key, detail) {
  try {
    mkdirSync(stateDirectory(), { recursive: true })
    writeFileSync(markerFile(key), `${JSON.stringify({ at: new Date().toISOString(), ...detail })}\n`, {
      flag: 'wx',
    })
    return true
  } catch {
    return false
  }
}

const realPath = (path) => {
  try {
    return realpathSync(path)
  } catch {
    return path
  }
}

/**
 * What makes this branch this branch: its oldest reflog entry, so a branch deleted and made again
 * under the same name is asked again. Empty when the reflog has expired.
 */
function branchInstance(repo, branch) {
  const log = gitProbe(['reflog', 'show', '--date=iso-strict', '--format=%gd %gs', branch], repo)
  return log?.trim().split('\n').pop() ?? ''
}

/** What makes this worktree this worktree: its `.git` file's inode, birth time and target, so a new one at the same path is asked again. */
function worktreeInstance(worktree) {
  try {
    const file = join(worktree, '.git')
    const { ino, birthtimeMs } = statSync(file)
    return `${ino}:${birthtimeMs}:${readFileSync(file, 'utf8').trim()}`
  } catch {
    return ''
  }
}

// -- Scanning -----------------------------------------------------------------------------------

/** Runs the skill's scanner and returns its JSON, or `undefined` when it fails or the deadline has passed. */
function runScan(arguments_, cwd) {
  const budget = BUDGET_MS - (Date.now() - startedAt)
  if (budget < 1000) return undefined
  try {
    return JSON.parse(
      execFileSync('python3', ['-I', SCAN, ...arguments_], {
        cwd,
        encoding: 'utf8',
        timeout: budget,
        maxBuffer: 64 * 1024 * 1024,
        stdio: ['ignore', 'pipe', 'ignore'],
      }),
    )
  } catch {
    return undefined
  }
}

/** Auto-memory folders are named after the folder with every non-alphanumeric character turned into "-". */
const projectFolder = (directory) => directory.replace(/[^A-Za-z0-9]/g, '-')

/**
 * The session's auto-memory folder, or '' when it has none. Claude Code names it after the repo
 * root when the session is in a repo, so a subfolder or a worktree shares its repo's folder, and
 * after the session folder when it is not in a repo.
 */
function autoMemoryName(sessionDirectory) {
  let root = sessionDirectory
  try {
    const common = gitProbe(['rev-parse', '--git-common-dir'], sessionDirectory)?.trim()
    if (common && basename(resolve(sessionDirectory, common)) === '.git') {
      root = dirname(resolve(sessionDirectory, common))
    }
  } catch {
    // Not readable as a repo: the folder itself names it.
  }
  return (
    [root, realPath(root)]
      .map(projectFolder)
      .find((name) => existsSync(join(homedir(), '.claude', 'projects', name, 'memory'))) ?? ''
  )
}

const ticketOf = (branch) => branch.match(/[A-Za-z][A-Za-z0-9]*-\d+/)?.[0].toLowerCase()

/** True when a note's own text names the branch or its ticket. */
function namesTheWork(note, branch) {
  const needles = [ticketOf(branch), branch.length >= 8 ? branch.toLowerCase() : undefined].filter(Boolean)
  if (needles.length === 0) return false
  try {
    const text = readFileSync(note.path, 'utf8').slice(0, 100_000).toLowerCase()
    return needles.some((needle) => text.includes(needle))
  } catch {
    return false
  }
}

/**
 * The notes that look like this branch's work, and how many untriaged notes changed since it
 * started. The auto-memory folder is shared by every repo and branch of a workspace, so a date
 * alone counts other work. A note counts when this session first saved it, when it sits in this
 * repo's own memory, or when its text names the branch or its ticket. Personal agent memory never
 * counts. `undefined` when the scan fails, which the caller reads as "allow".
 */
function branchWork(repo, branch, input, sessionDirectory) {
  const name = autoMemoryName(sessionDirectory)
  const repoPrefix = realPath(repo) + sep
  const arguments_ = ['--repo', repo, '--scope', name ? 'all' : 'local', '--since-branch']
  if (name) arguments_.push(`--project=${name}`)
  const result = runScan(arguments_, sessionDirectory)
  if (!result) return undefined
  const notes = (result.notes ?? []).filter(
    (note) =>
      note.scope === `auto:${name}` ||
      note.scope.startsWith('agent-local:') ||
      note.scope.startsWith('repo-tracked:'),
  )
  const mine = notes.filter(
    (note) =>
      (input.session_id && note.session === input.session_id) ||
      realPath(note.path).startsWith(repoPrefix) ||
      namesTheWork(note, branch),
  )
  return { count: mine.length, total: notes.length, since: String(result.since ?? '').slice(0, 10), name }
}

// -- Stopping -----------------------------------------------------------------------------------

function prReason({ count, total, since, name }, repo, branch, subagent) {
  const one = count === 1
  const looks = `${count} untriaged memory note${one ? ' looks' : 's look'} like work on branch ${branch}`
  const scan = `--scope ${name ? 'all' : 'local'} --since-branch --repo ${repo}${name ? ` --project=${name}` : ''}`
  const exact = name ? ` Keep the notes whose scope is exactly auto:${name}.` : ''
  const head = `atomaut: ${looks}: this session saved ${one ? 'it' : 'them'}, or ${one ? 'it sits' : 'they sit'} in this repo's own memory, or ${one ? 'it names' : 'they name'} the branch or its ticket. The skill lists all ${total} untriaged notes changed since ${since}, and many may come from other work.`
  if (subagent) {
    return `${head} Do not open the PR yet, and do not retry it yourself. A subagent cannot ask the person, so return to your caller now and report that memory triage must run first: it runs the ${SKILL} skill in PR mode (scan with ${scan}).${exact} Then it starts you again.`
  }
  return `${head} Run the ${SKILL} skill in PR mode now (scan with ${scan}).${exact} Then run this same command again. This stops once per branch. If no person can answer questions, run the same command again to skip triage.`
}

/** The refusal reason for a Bash call to `gh pr create`, or `undefined` to allow it. */
function prRefusal(statements, input, env) {
  const index = statements.findIndex(({ text }) => PR_CREATE.test(text) && !HELP.test(text))
  if (index === -1 || env[SKIP_VARIABLE] === '1' || skipsInFront(statements[index].text, 'gh')) return
  const directory = directoryOf(statements, index, input.cwd || process.cwd())
  const repo = directory && findGitRoot(directory)
  if (!repo) return
  const branch = gitProbe(['rev-parse', '--abbrev-ref', 'HEAD'], repo)?.trim()
  if (!branch || branch === 'HEAD') return
  const key = ['pr', realPath(repo), branch, branchInstance(repo, branch)].join('\0')
  if (existsSync(markerFile(key))) return
  const found = branchWork(repo, branch, input, env.CLAUDE_PROJECT_DIR || input.cwd || process.cwd())
  if (!found || found.count === 0) return
  if (!claim(key, { kind: 'pr', repo, branch, count: found.count })) return
  return prReason(found, repo, branch, Boolean(input.agent_id))
}

/** `git [-C dir] worktree remove [flags] <path>`: the folder it names, resolved, or `undefined`. */
function removedWorktree(statements, cwd) {
  const index = statements.findIndex(({ text }) => WORKTREE_REMOVE.test(text))
  if (index === -1) return
  const { text } = statements[index]
  if (skipsInFront(text, 'git')) return
  const { global, rest } = text.match(WORKTREE_REMOVE).groups
  let directory = directoryOf(statements, index, cwd)
  if (!directory) return
  for (const option of (global.match(/"[^"]*"|'[^']*'|\S+/g) ?? []).filter((token) => token !== '-C')) {
    const path = expandPath(option)
    if (path === undefined) return
    directory = resolve(directory, path)
  }
  const named = (rest.match(/"[^"]*"|'[^']*'|\S+/g) ?? []).find((token) => !token.startsWith('-'))
  const path = named && expandPath(named)
  return path === undefined ? undefined : resolve(directory, path)
}

/** True for a linked worktree: its `.git` is a file that points at the main checkout's. A main checkout has a `.git` folder. */
const isLinkedWorktree = (path) => {
  try {
    return statSync(join(path, '.git')).isFile()
  } catch {
    return false
  }
}

/**
 * How many notes in the worktree's own `agent-memory-local` store removal would delete. All of
 * them, whatever a person decided: a note kept private stays in the worktree and goes with it. Only
 * a promoted note is safe, because its copy lives elsewhere.
 */
function lostWithWorktree(worktree) {
  const result = runScan(
    ['--repo', worktree, '--scope', 'local', '--include-marked', '--include-user'],
    worktree,
  )
  return (result?.notes ?? []).filter((note) => !note.promoted).length
}

function worktreeReason(count, worktree, subagent, again) {
  const one = count === 1
  const scan = `--scope local --include-marked --include-user --repo ${worktree}`
  const head = `atomaut: ${count} memory note${one ? '' : 's'} in the worktree ${worktree} ${one ? 'is' : 'are'} not promoted, and removing the worktree deletes ${one ? 'it' : 'them'}, whatever a person decided: a note kept private stays in the worktree.`
  if (subagent) {
    return `${head} Do not remove the worktree yet, and do not retry it yourself. A subagent cannot ask the person, so return to your caller now and report that memory triage must run first: it runs the ${SKILL} skill (scan with ${scan}, run from the worktree), then starts you again.`
  }
  return `${head} Run the ${SKILL} skill now (scan with ${scan}, run from the worktree). Promote a note, or move it out of the worktree. Then ${again} again. This stops once per worktree. If no person can answer questions, ${again} again to skip triage.`
}

/** Refuses once per worktree that still holds notes removal would delete. `again` says how the reader retries. */
function worktreeGuard(worktree, input, env, again) {
  if (!worktree || env[SKIP_VARIABLE] === '1' || !isLinkedWorktree(worktree)) return
  const key = ['worktree', realPath(worktree), worktreeInstance(worktree)].join('\0')
  if (existsSync(markerFile(key))) return
  const count = lostWithWorktree(worktree)
  if (count === 0) return
  if (!claim(key, { kind: 'worktree', worktree, count })) return
  return worktreeReason(count, worktree, Boolean(input.agent_id), again)
}

/**
 * The refusal reason for this hook input, or `undefined` to allow it. An error is the hook's to
 * report: it allows the command and tells the person.
 */
export function refusal(input, env = process.env) {
  if (input.tool_name === 'ExitWorktree') {
    if (input.tool_input?.action !== 'remove') return
    return worktreeGuard(
      input.cwd && findGitRoot(input.cwd),
      input,
      env,
      'call ExitWorktree with the same arguments',
    )
  }
  const command = String(input.tool_input?.command ?? '')
  if (input.tool_name !== 'Bash' || !/\b(?:gh|worktree)\b/.test(command)) return
  const statements = statementsOf(command)
  return (
    prRefusal(statements, input, env) ??
    worktreeGuard(removedWorktree(statements, input.cwd || process.cwd()), input, env, 'run the same command')
  )
}
