---
name: reporter
description: Use this skill after a task-loop run finishes (all tasks done, or the run stopped at an iteration cap, a needs_review flag, or an error) to produce a final audit report. Reads the iteration logs, tasks.json, and git history to summarize what passed, what failed, how many iterations each task took, and — critically — confirms via git diff that no previously-passing test file was modified during the run. Trigger on phrases like "generate the report", "summarize this run", or whenever a task-loop run has stopped or completed and the user wants a summary.
---

# reporter

Produces the audit report for one run. Reads only — never modifies `tasks.json`,
test files, or implementation code.

## Steps

### 1. Gather inputs
- All `logs/run-<n>/iteration-*.json` files for the run being reported on.
- `tasks.json` — current state of every task, filtered to this run's tasks (`run: n`)
  plus a quick check of earlier runs' status for the regression-summary section.
- Git history for the commits made during this run (identifiable by the
  `ralph: <task_id> - ...` commit message convention).

### 2. Per-task summary
For each task in this run with status `todo`, `test_written`, `done`, `needs_review`,
or `blocked` (i.e. everything that passed the approval gate), report: final status,
number of iterations it took (count of log entries referencing this task id), and its
one-line `notes`. Call out specifically any task that took notably more iterations than
the others — that's a signal the task was under-specified or too large, worth knowing
for the next PRD round, not just this one.

List `rejected` tasks from this run separately, as their own short section (id, title,
and the reason from `notes`) — don't fold them into the pass/fail summary above and
don't omit them; a human explicitly decided not to build these, and that decision is
part of this run's record too. Never report on tasks still sitting at `proposed` — those
haven't been decided yet and belong to a future report, not this one.

### 3. The test-integrity check — this is the section that matters most
For every test file that existed before this run started, run a `git diff` between the
commit immediately before this run began and the final commit of this run, scoped to
that file. Report explicitly:
- **Zero changes** (expected, default case) — state this plainly as a confirmed pass,
  not just an absence of a red flag.
- **Any change to an old test file** — quote the diff. Cross-reference against
  `tasks.json`: was this change associated with a task whose `supersedes` field
  explicitly named the old task, and was that supersede relationship itself present in
  the task list before implementation started (i.e., pre-approved by a human during
  planning, not introduced mid-run)? State the answer directly — don't just show the
  diff and let the reader infer whether it was sanctioned.
- If an old test changed WITHOUT a corresponding `supersedes` relationship: flag this
  as the single most important line in the report. This is the exact failure mode the
  whole review-gate design exists to catch.

### 4. Anomalies
Flag anything outside the expected pattern:
- Files modified by a task's commit that aren't obviously related to that task's
  acceptance criteria.
- Any task marked `done` where the log shows the full-suite check failing on its final
  recorded iteration (orchestrator/agent disagreement — should be rare given the
  orchestrator's independent re-verification, but worth a check).
- Repeated `blocked` or `needs_review` states on the same task across multiple resumed
  attempts.

### 5. Totals
State the completion ratio as "X/Y **approved** tasks done" for this run, where Y is
this run's tasks *excluding* any `rejected` during planning — a rejected task was never
meant to run, and folding it into the denominator would make a batch of declined
repo-audit suggestions look like failed work. Add a one-line "(N tasks rejected during
planning, excluded above)" note when N > 0. Then report iteration count, wall-clock
duration (from first to last log timestamp), and — if the logs include cost/token
data — total cost. If cost data isn't present in the logs, say so rather than omitting
the section silently.

### 6. Write report-run-<n>.md and stop
Structure: overall summary at the top (X/Y tasks done, test-integrity check result,
any flags), then per-task detail, then anomalies, then totals. Lead with the
test-integrity result — it's the thing a reader should see even if they read nothing
else.

## What this skill must never do
- Never modify tasks.json, test files, source code, or progress.md.
- Never soften or omit a flagged test-integrity issue to make the report read cleanly —
  that section existing to be skimmed past defeats its purpose.
