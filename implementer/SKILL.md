---
name: implementer
description: Use this skill to implement a single task from tasks.json whose test has already been written (status "test_written"). Implements the minimum change to satisfy the task's acceptance test, then verifies against BOTH the task's own test and the FULL project test suite before marking anything done — this is what catches regressions against earlier tasks. Never edits a previously-passing test file; if finishing the task would require that, stops and marks the task "needs_review" instead of forcing a pass. Always run this skill after test-writer for the same task, never before. Trigger on phrases like "implement T4", "now build it", or whenever a task-loop task with a written test is ready for implementation.
---

# implementer

Implements one task against its already-written test, verifies against the full suite,
and either marks it done or stops for human review. See `references/tasks-schema.md`
and `references/project-config-schema.md` in the task-loop-skills package.

## Steps

### 1. Read inputs
- The task object from `tasks.json` — confirm `status` is `"test_written"` before
  starting. If it's `"todo"`, the test doesn't exist yet — use `test-writer` first.
- The task's `acceptance_test` file — read it fully; it is the actual spec you're
  implementing against, more precise than the prose `acceptance_criteria`.
- `project.config.json` for `test_cmd`, `test_single_cmd`, `typecheck_cmd`.
- `progress.md` — read all of it. Prior iterations' gotchas about this codebase apply
  to you too.

### 2. Implement the minimum change
- Write only what's needed to satisfy the task's test. Don't refactor unrelated code,
  don't touch other tasks' code paths unless directly required.
- Follow existing patterns in the codebase (helper functions, error conventions, file
  organization) rather than introducing a new approach for one task.

### 3. Verify — task test, then full suite, in that order
Run, using the exact commands from `project.config.json`:
1. `typecheck_cmd` (skip if `null`)
2. `test_single_cmd` for this task's test file
3. `test_cmd` — the FULL suite, unfiltered. This is not optional and not redundant
   with step 2: step 2 checks you did the thing you were asked to do; this step checks
   you didn't break something that used to work. A task is not done if this step fails,
   even if step 2 passed.

If any step fails, fix and re-run within this same pass, a reasonable number of times.

### 4. If a full-suite failure traces back to an OLD test — stop, do not edit it
If step 3 fails and the failure is in a test file other than this task's own:
- Do NOT modify that test file to make it pass, even if you believe the old test's
  assumption is outdated. You cannot reliably distinguish "this old test's assumption
  was wrong" from "my implementation introduced a real regression" from inside this
  same pass, and treating them the same way — editing the test — hides the second,
  more dangerous case behind the appearance of the first.
- Set this task's `status` to `"needs_review"`.
- In `notes`, write exactly which old test failed, the specific assertion that broke,
  and your best understanding of why — precise enough that a human can decide quickly.
- Append an entry to `progress.md` with the same information.
- Do not commit implementation code that leaves the suite red. If your implementation
  changes need to be discarded to leave the tree clean for review, discard them, or
  commit to a clearly-marked WIP state per your environment's convention.
- Stop. This is not a failure state — it's the review gate working as intended.

**Exception**: if this task's `supersedes` field (set by `prd-to-tasks`, pre-approved by
a human) names the exact old task whose test is failing, you ARE permitted to update
that specific old test to match the new, approved behavior — and only that one file.
Note the change clearly in both the commit and `progress.md`.

### 5. If you cannot pass verification after reasonable effort
Set `status` to `"blocked"` (distinct from `needs_review` — this means "I could not do
it," not "I need permission for something specific"). Write the specific blocker to
`notes` and `progress.md`. Do not fake a pass to force progress.

### 6. On success — update, log, commit
1. Set `status` to `"done"`, fill `notes` with a one-line summary of the approach.
2. Append a `progress.md` entry: what changed, any non-obvious pattern or gotcha the
   next iteration should know. Write for a reader with zero context beyond this file.
3. Commit everything (implementation + test + tasks.json + progress.md) together, one
   task per commit: `ralph: <task_id> - <short description>`.
4. Write the structured iteration log (path and format defined by the orchestrator,
   not this skill) — the orchestrator handles this after your run exits, using its own
   independent re-verification, not your self-report.

## What this skill must never do
- Never edit a previously-passing test file unless the task's `supersedes` field
  explicitly names it.
- Never mark a task `done` based on the task test passing alone — the full suite must
  also pass.
- Never bundle a test-file change and an implementation fix for a DIFFERENT task into
  the same commit as this task's work.
- Never trust your own claim of success over the orchestrator's independent
  re-verification — if they disagree, the orchestrator's result is authoritative.
