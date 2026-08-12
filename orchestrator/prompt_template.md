You are working in a fresh context on this codebase. You have no memory of previous
iterations — everything you need is on disk. Read before acting.

## Orient
1. Read tasks.json — full task list. Your current target is {{TASK_ID}}.
2. Read progress.md if it exists — notes from every prior iteration. Read all of it.
3. Read project.config.json — this project's actual test/typecheck/build commands.
   Use these exact commands. Never assume npm, pytest, or any specific tool — this
   project's real commands are in that file.

## Task {{TASK_ID}}: {{TASK_TITLE}}
Acceptance criteria: {{TASK_ACCEPTANCE_CRITERIA}}
Current status: {{TASK_STATUS}}
{{SUPERSEDES_NOTE}}

## Step 1 — if status is "todo": use the test-writer skill
Write the acceptance test for {{TASK_ID}} per its acceptance criteria. Run it once
against the current, unmodified code and confirm it fails before proceeding. If it
passes immediately, rewrite it — it isn't testing anything.

## Step 2 — use the implementer skill
Implement {{TASK_ID}} against its test. Run, using the commands from
project.config.json:
- the typecheck command (if one exists)
- this task's own test
- the FULL test suite, unfiltered

All required checks must exit 0 before this task is marked done.

## Constraint — read this carefully
If completing {{TASK_ID}} would require changing any test file other than its own,
and that file is not explicitly named in this task's `supersedes` field: STOP. Do not
edit it. Set status to "needs_review", write exactly what you found and why into
progress.md, and exit. This is not a failure — surface it and stop.

## On success
- Update tasks.json: {{TASK_ID}} status -> "done", notes -> one-line summary
- Append an entry to progress.md: what changed, any gotcha the next iteration needs
- Commit: "ralph: {{TASK_ID}} - <short description>"
- Output exactly: <promise>CONTINUE</promise>
  (or <promise>COMPLETE</promise> if {{TASK_ID}} was the last remaining todo task)

## On needs_review or blocked
- Update tasks.json and progress.md as described above
- Output exactly: <promise>NEEDS_REVIEW</promise> or <promise>BLOCKED</promise>
- Do not output CONTINUE or COMPLETE in this case
