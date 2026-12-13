/**
 * Where the repo is, and what changed in it.
 *
 * Not a hook. Every hook here needs to locate a repo and read a diff out of it.
 * Nothing below knows what a Clean Code candidate is.
 */
import { spawnSync } from 'node:child_process'
import { existsSync, statSync } from 'node:fs'
import { dirname, join } from 'node:path'

import { focusNotices, notice } from './hook-io.mjs'

let override = null

/**
 * Pins the repo these hooks operate on for the rest of this process.
 *
 * Each hook calls this once with the file it was handed, because the repo is a
 * property of the *edit*, not of the session. `CLAUDE_PROJECT_DIR` is where Claude
 * Code started, which is the repo only when the session was started there — start
 * it in a multi-repo workspace and every path below resolves against the wrong
 * tree, silently, because `git` in a non-repo returns nothing and a gate reads that
 * as "nothing changed".
 */
export function setProjectRoot(root) {
  override = root || null
  focusNotices(override)
}

export function projectRoot() {
  return override || process.env.CLAUDE_PROJECT_DIR || process.cwd()
}

/** A diff of a whole branch can pass the 1 MB default, and an overflow is a failure, not an empty diff. */
const MAX_OUTPUT = 64 * 1024 * 1024

/**
 * What `git rev-parse --local-env-vars` prints. A hook run from a git hook or `rebase --exec`
 * inherits them, and `GIT_DIR` then points every command below at another repo.
 */
const LOCAL_ENV_VARS = [
  'GIT_ALTERNATE_OBJECT_DIRECTORIES',
  'GIT_COMMON_DIR',
  'GIT_CONFIG',
  'GIT_CONFIG_COUNT',
  'GIT_CONFIG_PARAMETERS',
  'GIT_DIR',
  'GIT_GRAFT_FILE',
  'GIT_IMPLICIT_WORK_TREE',
  'GIT_INDEX_FILE',
  'GIT_NO_REPLACE_OBJECTS',
  'GIT_OBJECT_DIRECTORY',
  'GIT_PREFIX',
  'GIT_REPLACE_REF_BASE',
  'GIT_SHALLOW_FILE',
  'GIT_WORK_TREE',
]

/** The environment git runs in: the hook's own, without the variables that redirect it. */
function gitEnvironment() {
  const env = { ...process.env, LC_ALL: 'C' }
  for (const name of LOCAL_ENV_VARS) delete env[name]
  return env
}

function runGit(arguments_, root) {
  const result = spawnSync('git', arguments_, {
    cwd: root,
    encoding: 'utf8',
    env: gitEnvironment(),
    maxBuffer: MAX_OUTPUT,
    stdio: ['ignore', 'pipe', 'pipe'],
  })
  if (result.error) {
    // spawnSync reports a missing cwd as ENOENT, the same code as a missing git.
    const cause = existsSync(root) ? result.error.message : 'the folder does not exist'
    throw new Error(`git ${arguments_[0]} could not run in ${root}: ${cause}`)
  }
  return result
}

/**
 * Runs git in the pinned repo, or in `root` when a caller names one. Returns '' when no folder at or
 * above `root` holds a `.git`, and throws on any other failure: git missing, a `safe.directory`
 * refusal, a bad ref, a worktree whose main clone has moved. A gate reads '' as "nothing changed",
 * so a failure that also returned '' passed silently. git's own "not a git repository" is not
 * trusted for this, because it says that for a broken `.git` link too.
 */
export function git(arguments_, root = projectRoot()) {
  const { status, stdout, stderr } = runGit(arguments_, root)
  if (status === 0) return stdout
  if (findGitRoot(root) === null) return ''
  throw new Error(`git ${arguments_.join(' ')} failed in ${root}: ${stderr.trim().split('\n')[0]}`)
}

/**
 * Like `git`, for a question whose "no" is a non-zero exit, such as whether a ref exists. Returns
 * null on a non-zero exit. Still throws when git cannot run at all.
 */
export function gitProbe(arguments_, root = projectRoot()) {
  const { status, stdout } = runGit(arguments_, root)
  return status === 0 ? stdout : null
}

/** The git repo containing `startPath`, whether or not it has adopted the hooks. */
export function findGitRoot(startPath) {
  if (!startPath) return null
  let directory = startPath
  try {
    if (!statSync(startPath).isDirectory()) directory = dirname(startPath)
  } catch {
    directory = dirname(startPath)
  }
  for (;;) {
    if (existsSync(join(directory, '.git'))) return directory
    const parent = dirname(directory)
    if (parent === directory) return null
    directory = parent
  }
}

/** git's empty tree. A diff against it shows every file, which is what a repo with no commit has changed. */
const EMPTY_TREE = '4b825dc642cb6eb9a060e54bf8d69288fbee4904'

/** `HEAD`, or the empty tree while `root` has no commit yet, where `git diff HEAD` fails. */
export function headOrEmptyTree(root = projectRoot()) {
  return gitProbe(['rev-parse', '--verify', '--quiet', 'HEAD'], root) === null ? EMPTY_TREE : 'HEAD'
}

/** One hook run is one process, and neither `origin/HEAD` nor `HEAD` moves inside it. */
const baseMemo = new Map()

/** Where the default branch may be, in order. A clone made by `git init` and `fetch` has no `origin/HEAD`. */
const DEFAULT_BRANCH_REFS = ['refs/remotes/origin/HEAD', 'refs/remotes/origin/main', 'refs/remotes/origin/master']

/**
 * What a diff compares against when the caller names nothing.
 *
 * `origin/HEAD`, not `@{upstream}`: the upstream of a pushed feature branch is its
 * own remote copy, so diffing against it reports nothing from the moment the branch
 * is pushed. The merge base, so commits landing on the base meanwhile are not
 * attributed here. `HEAD` is the fallback, which sees less rather than failing closed,
 * and a clone that has a remote but no default branch ref gets a notice saying so.
 *
 * A single commit, not a `base...HEAD` range. A range compares two commits, so the
 * working tree was invisible: in any clone with `origin/HEAD`, an edit not yet
 * committed raised nothing and the turn that wrote it was waved through. Diffing
 * one commit compares it with the working tree, which holds the branch's commits too.
 *
 * Every gate diffs, and each one used to decide this for itself: two took the
 * working tree, one hardcoded `HEAD`, one passed no ref at all. That is why both
 * Stop gates went silent the moment work was committed.
 */
export function baseRange(baseRef) {
  if (baseRef) return baseRef
  const root = projectRoot()
  if (!baseMemo.has(root)) baseMemo.set(root, mergeBase(root))
  return baseMemo.get(root)
}

function mergeBase(root) {
  const base = DEFAULT_BRANCH_REFS.find((ref) => gitProbe(['rev-parse', '--verify', '--quiet', ref], root) !== null)
  const merged = base && gitProbe(['merge-base', base, 'HEAD'], root)?.trim()
  // Any remote, not only `origin`: a clone whose only remote is `upstream` has none of these refs.
  if (gitProbe(['remote'], root)?.trim()) {
    if (!base) notice(`atomaut: ${root} has no origin/HEAD, so only uncommitted work was checked. Run \`git remote set-head origin -a\` there, naming your remote if it is not origin.`, root)
    else if (!merged) notice(`atomaut: ${root} has no merge base with ${base}, so only uncommitted work was checked. A shallow clone does this: run \`git fetch --unshallow\` there.`, root)
    else if (base !== DEFAULT_BRANCH_REFS[0]) notice(`atomaut: ${root} has no origin/HEAD, so the branch was compared with ${base}. Run \`git remote set-head origin -a\` there.`, root)
  }
  return merged || headOrEmptyTree(root)
}

/** One hook run is one process and the working tree does not change inside it. */
const uncommittedMemo = new Map()

/**
 * Tracked paths in `root` with changes that are not committed yet, against `HEAD`.
 *
 * The opposite of `baseRange`. That one reaches back across the whole branch; this one reaches
 * only as far as the last commit, so finished work that already landed on the branch is absent.
 *
 * Takes the root rather than the pinned repo, so a caller that has not pinned one cannot read
 * the wrong tree and get `[]`, which a gate reads as "nothing changed".
 *
 * Paths are relative to `root` (`--relative`), not to the top of the repo. In a monorepo app the two
 * differ, and a gate that matches `src/...` would see `apps/ui-a/src/...` and find nothing.
 *
 * Tracked files only: a file a shell command created and git has not seen is not listed. The
 * index is read as well as the working tree, because a change that was staged and then undone
 * in the working tree is invisible to a diff against `HEAD` alone.
 */
export function uncommittedPaths(root) {
  if (uncommittedMemo.has(root)) return uncommittedMemo.get(root)
  const names = [
    ...git(['diff', '--name-only', '--relative', headOrEmptyTree(root), '--'], root).split('\n'),
    ...git(['diff', '--cached', '--name-only', '--relative', '--'], root).split('\n'),
  ].filter(Boolean)
  const paths = [...new Set(names)]
  uncommittedMemo.set(root, paths)
  return paths
}

/**
 * Paths a predicate accepts, across the working tree, the index, and this branch's commits.
 * Relative to the pinned root, like `uncommittedPaths`.
 */
export function changedPathsMatching(isRelevant, baseRef) {
  const names = git(['diff', '--name-only', '--relative', baseRange(baseRef), '--']).split('\n').filter(Boolean)
  const staged = git(['diff', '--cached', '--name-only', '--relative', '--']).split('\n').filter(Boolean)
  return [...new Set([...names, ...staged])].filter(isRelevant)
}
