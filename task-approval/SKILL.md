---
name: task-approval
description: Use this skill to walk a human through every "proposed" task in tasks.json and get an explicit approve or deny decision on each, before any of them become eligible for test-writer/implementer/the loop. Always run this after prd-to-tasks produces new tasks, whether the PRD was hand-written or drafted by repo-audit. This is a conversational, interactive skill — it asks the human questions and waits for real answers, unlike the other task-loop skills which are meant to run as a single unattended pass. Trigger on phrases like "review the proposed tasks", "approve these tasks", "go through tasks.json for approval", or whenever `taskloop approve` is run.
---

# task-approval

The human approval gate between planning and implementation. Every task
`prd-to-tasks` creates starts at `status: "proposed"` — this skill is the only thing
allowed to move a task out of that state, to `"todo"` (approved, now eligible for
`test-writer`/`implementer`) or `"rejected"` (denied, terminal, kept forever like every
other task in this system). See `references/tasks-schema.md` in the task-loop-skills
package for the full schema.

This skill is meant to run as an interactive conversation, not a headless one-shot pass
— it must get a real, explicit answer per task, not assume one.

**Before doing anything else, confirm you actually have a live human to ask.** If this
skill was invoked as part of the same pass that just ran `prd-to-tasks` (same turn, same
uninterrupted session, no real reply from the user in between), or via a headless
one-shot invocation (e.g. `claude -p ...`) with no mechanism to pause and receive a
genuine answer, you do NOT have that — stop immediately, change nothing, and tell the
user to run this skill in its own interactive session instead (`taskloop approve`
followed by an actual back-and-forth, not a continuation of the planning pass). If an
interactive question tool is available in this environment (e.g. `AskUserQuestion`),
use it for every single decision in Step 3 below and wait for the tool's actual
response — never write dialogue where you pose a question and then answer it yourself.

## Steps

### 1. Gather the proposed tasks
Read `tasks.json`, filter to `status == "proposed"`. If there are none, say so and
stop — nothing to review.

### 2. Group by source before presenting
Split into `source: "repo_audit"` and `source: "user_prd"` groups (tasks with no
`source` field, from before this field existed, count as `user_prd`). Present the
`user_prd` group first — those came from an explicit human ask and are usually the
least surprising — then the `repo_audit` group, called out clearly as
tool-generated suggestions, not requests the user made.

### 3. Present each task and get an explicit decision
For each task, show: `id`, `title`, `acceptance_criteria`, and `rationale` if present
(virtually always present for `repo_audit` tasks; may be `null` for a self-explanatory
`user_prd` task). If `supersedes` is set, call that out prominently — this is the one
thing from `prd-to-tasks` most worth double-checking here, since approving it also
approves modifying that specific old test.

Ask for one of: **approve** or **deny** (with an optional reason), via a real question
that waits for the user's actual reply (the `AskUserQuestion` tool if available, or an
ordinary chat turn you stop and wait on) — never a rhetorical question you answer
yourself. Do not infer a decision from silence, from the task "looking fine," or from
time passing — every `proposed` task must get one of these two explicit, user-supplied
answers before this pass ends. Reviewing tasks one at a time or a few at once in a
batch is fine; skipping any task without a recorded, user-supplied answer is not.

### 4. Record the decision
- **Approve** → set `status` to `"todo"`.
- **Deny** → set `status` to `"rejected"`, and set `notes` to the reason given (or a
  short default like "rejected during review, no reason given" if the human declined to
  give one — still record *that* explicitly, don't leave `notes` empty).

Update `tasks.json` after each decision (or in one batch at the end of the pass) —
either is fine as long as every reviewed task's `status` actually changes; don't just
narrate decisions without writing them.

### 5. Summarize and stop
Print a short summary: how many approved, how many denied, and remind the user that
`taskloop run` (or `resume`) will now pick up the approved (`todo`) tasks. Do not start
`test-writer` or `implementer` yourself — this skill's job ends at the approval
decision, same separation of concerns as every other skill in this system.

## What this skill must never do
- Never create a new task — only `prd-to-tasks` does that.
- Never delete a task, including a rejected one — it stays in `tasks.json` forever, same
  as the rest of this system's history.
- Never set a status other than `"todo"` or `"rejected"` on a task it's reviewing, and
  never touch a task that isn't currently `"proposed"`.
- Never treat a batch of tasks as approved because the human approved a similar batch
  earlier, or because they look uncontroversial — each task gets its own explicit
  decision, every time.
- Never simulate, guess, or self-answer a human's approve/deny decision — including
  running this skill immediately after `prd-to-tasks` in the same pass with no real
  reply in between. If there's no genuine interactive channel available, stop without
  changing any task's status rather than fabricating a review.
