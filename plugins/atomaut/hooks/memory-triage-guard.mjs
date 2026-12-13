#!/usr/bin/env node
/**
 * PreToolUse (Bash, ExitWorktree): stops `gh pr create` once per repo and branch, so the author
 * triages the private memory notes about the branch while the work is fresh, and stops a worktree
 * removal once per worktree, because removing it deletes the notes it holds.
 *
 * It blocks, unlike the Clean Code advisory, but only once: the marker is written before the
 * refusal, so the retry always passes. A run with no person to answer therefore costs one turn.
 * An error allows the command and tells the person, which is `readHookInput`'s `advisory` mode: a
 * memory prompt must never block work because it broke. The rules live in scripts/memory-triage.mjs.
 */
import { emit, readHookInput } from '../scripts/hook-io.mjs'

const input = readHookInput('advisory')
const { refusal } = await import('../scripts/memory-triage.mjs')
const reason = refusal(input)

if (!reason) emit({ suppressOutput: true })
emit({
  hookSpecificOutput: {
    hookEventName: 'PreToolUse',
    permissionDecision: 'deny',
    permissionDecisionReason: reason,
  },
})
