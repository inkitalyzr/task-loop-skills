---
name: test-writer
description: Use this skill when implementing a single task from tasks.json and its acceptance test does not exist yet. Writes the test file BEFORE any implementation code, based on the task's acceptance_criteria, then runs it once against the current (unmodified) code to confirm it actually fails — catching vacuous tests that would pass regardless of implementation. Always use this skill before the implementer skill for any task whose status is "todo". Trigger on phrases like "write the test for this task", "start T4", or whenever a task-loop task needs its acceptance test authored.
---

# test-writer

Writes one task's acceptance test, before any implementation exists. See
`references/tasks-schema.md` and `references/project-config-schema.md` in the
task-loop-skills package for the schemas this reads.

## Steps

### 1. Read inputs
- The specific task object from `tasks.json` — use its `acceptance_criteria` as the
  spec, not the `title` (the title is a label, the criteria is the contract).
- `project.config.json` — for `language`, `test_file_convention`, and `test_single_cmd`.
- `progress.md` if present — check for any noted gotchas relevant to this area of the
  code (shared helpers, non-obvious coercions, existing patterns to follow).

### 2. Write the test file
- Path: `test_file_convention` from `project.config.json` with `{task_id}` substituted.
- Cover every distinct condition in `acceptance_criteria` — if the criteria lists three
  checkable conditions, the test should have (at least) three assertions or cases, not
  one broad check that happens to touch all three.
- Match the existing test suite's style and imports where a suite already exists —
  don't introduce a second testing convention into a codebase that already has one.
- Write real assertions on actual values, never `expect(result).toBeDefined()` or
  equivalent placeholder checks.

### 3. Sanity-check the test against the CURRENT code — mandatory, not optional
Run `test_single_cmd` (with `{test_file}` substituted for the file you just wrote)
against the codebase exactly as it currently is, before writing or changing any
implementation code.
- **If it fails**: correct — the behavior doesn't exist yet, which is what a test
  written before implementation should show. Continue to step 4.
- **If it passes immediately**: the test is vacuous — it isn't actually checking the
  behavior in question, or the behavior coincidentally already satisfies a check that's
  too loose. Rewrite the test to be more specific and re-run this check. Do not proceed
  to implementation with a test that passed before any code was written for it.

### 4. Update tasks.json and stop
Set this task's `status` to `"test_written"`, `acceptance_test` to the file path. Do
not implement anything — that's the next skill's job. Do not commit yet; leave that to
`implementer` so the test and implementation land together as one reviewable unit.

## What this skill must never do
- Never write or modify implementation source code.
- Never edit an existing test file for a different, already-`done` task — even if it
  seems related. Write a new test for this task only.
- Never mark a task `done` — only `"test_written"`, at most.
- Never skip the pre-implementation failure check to save time. This check is what
  catches the loop grading its own homework with a rigged exam.
