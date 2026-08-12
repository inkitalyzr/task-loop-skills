---
name: prd-to-tasks
description: Use this skill whenever the user provides a PRD, feature spec, or natural-language requirements document and wants it broken down into small, independently-testable tasks for the task-loop system. This includes both the first PRD for a project AND any later PRD adding new features to a project that already has tasks.json from a previous round — the skill handles both cases and detects which one applies. Trigger on phrases like "break this PRD into tasks", "turn this spec into tasks.json", "here's a new PRD for round 2", or whenever a PRD.md-style document is mentioned alongside wanting task-loop-style implementation.
---

# prd-to-tasks

Turns a natural-language PRD into `tasks.json`. Writes no code — this is a pure
planning pass. See `references/tasks-schema.md` in the task-loop-skills package for the
exact schema.

## Step 0 — determine which mode you're in
Check whether `tasks.json` already exists in the project.
- **Doesn't exist** → first-round planning (see below).
- **Exists** → subsequent-round planning (see below). Determine the next run number by
  taking the highest `run` value already present in `tasks.json` and adding 1.

## First-round planning
1. Read the PRD in full before writing anything.
2. Break it into tasks sized so each is completable and testable in one sitting — not
   "implement the whole auth system," not five tasks for what's really one change. A
   good size: one endpoint, one function's behavior, one bug fix, one validation rule.
3. Order tasks by dependency — nothing should depend on a task that appears later in
   the list.
4. For each task, write `acceptance_criteria` as a specific, checkable statement, not a
   restatement of the title. "Handle errors gracefully" is not acceptance criteria.
   "Missing `title` field returns 400 with `{error: 'title is required'}`" is.
5. Assign ids `R1-T1`, `R1-T2`, ... in the order you'd want them attempted.
6. Write `tasks.json` with all tasks at `status: "todo"`, `supersedes: null`, `run: 1`.
7. Stop. Print the task list for the user to review before anything executes.

## Subsequent-round planning (a new PRD, tasks.json already has history)
1. Read the new PRD, the existing `tasks.json` in full, and `progress.md` if present —
   you need to know what's already built and what past iterations learned before you
   can plan sensibly on top of it.
2. Break the new PRD into tasks the same way as first-round planning.
3. **Before finalizing each new task, check it against every existing task's
   `acceptance_criteria` — not just its title.** Ask specifically: does satisfying this
   new task's acceptance criteria require behavior that contradicts an existing `done`
   task's acceptance criteria? Two tasks touching the same file is not itself a conflict;
   a genuine conflict is when the new requirement and an old, already-verified
   requirement cannot both be true at once.
4. If you find a genuine conflict:
   - Do NOT silently resolve it or silently drop the old requirement.
   - Set `supersedes` on the new task to the old task's id.
   - In `notes`, state plainly what's changing and why, quoting the specific line from
     the new PRD that drives the change.
   - Flag this prominently in your summary to the user — this is the one thing they
     must approve before the loop runs, not something to bury in a long task list.
5. Assign ids `R<n>-T1`, `R<n>-T2`, ... continuing the numbering scheme, `run: <n>`.
6. Append the new tasks to the existing `tasks.json` array — never remove or renumber
   the tasks from earlier rounds.
7. Stop. Print the new tasks, with any `supersedes` flags called out separately and
   clearly from the rest, for the user to review.

## Sizing guidance (applies to both modes)
- If a task's acceptance criteria has more than ~3 distinct checkable conditions,
  consider splitting it.
- If two tasks would need to touch the exact same lines of code to satisfy their
  acceptance criteria independently, consider merging them — that's a sign they're
  really one task.
- Prefer explicit numbers, status codes, and field names in acceptance criteria over
  words like "properly," "correctly," or "appropriately" — those words are where
  ambiguity hides and where a later `test-writer` pass will have to guess.

## What this skill must never do
- Never write or modify implementation code.
- Never write or modify test files — that's `test-writer`'s job, and it happens per-task
  during the loop, not during planning.
- Never mark a task `done` — only `implementer` does that, and only after verification.
- Never silently overwrite a conflict rather than flagging it with `supersedes`.
