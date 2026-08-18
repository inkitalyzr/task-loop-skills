---
name: repo-audit
description: Use this skill when the user wants task-loop to find its own work — scanning the existing codebase for opportunities to improve user experience, clean up messy or duplicated code, or improve efficiency, rather than starting from a hand-written PRD. Writes a draft PRD.md-style document (PRD-audit.md) describing what it found, for the user to review before it ever reaches prd-to-tasks. Trigger on phrases like "scan the repo for improvements", "find things we could clean up", "audit this codebase and propose a PRD", or whenever `taskloop plan --audit` is run. Never writes tasks.json directly — that's still prd-to-tasks's job, on the PRD this skill produces.
---

# repo-audit

Scans the current codebase and drafts a PRD describing concrete opportunities to
improve it — UX, code cleanliness, and efficiency — in the same natural-language shape
`prd-to-tasks` already expects from a human-written PRD. Writes no code, writes no
`tasks.json` — this is a pure analysis-and-drafting pass, same as `prd-to-tasks` itself
never writing code.

## Steps

### 1. Read `project.config.json` first
Use `language` and any monorepo `notes` to know what you're looking at before scanning.
If `project.config.json` doesn't exist yet, tell the user to run `stack-profile` first —
don't guess the stack from scratch.

### 2. Scan for opportunities across three lenses
Look across the codebase (source files, not generated/vendored/build output) for
findings in each of these categories. Not every category needs findings — an empty
category is a legitimate outcome, not a failure to look hard enough.

- **User experience**: confusing or inconsistent CLI/API output, missing error messages
  or error messages that don't say what went wrong, undocumented required setup steps,
  inconsistent flag/option naming across similar commands, silent failures that should
  surface something to the user.
- **Cleaner code**: duplicated logic that should be one shared function, dead code
  (unused exports, unreachable branches, commented-out blocks left in place), files or
  functions doing clearly more than one job, inconsistent patterns where the rest of the
  codebase already has an established convention (e.g. one file rolling its own error
  handling when every other file uses a shared helper).
- **Efficiency**: obviously redundant work (re-computing something already available,
  re-reading a file already in memory, an O(n^2) loop over data that's already sorted or
  indexable), unnecessary synchronous blocking where the codebase's own patterns already
  use async/parallel elsewhere.

For each finding, note: the specific file(s)/location, what's wrong in concrete terms
(not "could be cleaner" — name the actual duplication, the actual missing check, the
actual redundant call), and a rough sense of impact (how much this would help) versus
effort (how contained the fix is).

### 3. Filter before writing anything down
Not every finding earns a task. Drop:
- Purely stylistic preferences with no established convention either way in this
  codebase (e.g. tabs vs. spaces where both already coexist) — these aren't
  improvements, they're taste, and don't belong in a PRD meant to be approved on merit.
- Anything that would require a product/business decision, not just a code change
  (e.g. "should this feature exist at all") — that's out of scope for this skill; only
  the "how it's built" surface is in scope.
- Findings you can't state a concrete, checkable fix for. If you can't say what "fixed"
  looks like, it isn't ready to be a task yet.

### 4. Write the draft PRD
Write `PRD-audit.md` (or `PRD-audit-<n>.md` if `PRD-audit.md` already exists from an
earlier audit, so past drafts aren't silently overwritten) with:
1. The literal first line `<!-- generated-by: repo-audit -->` — this is how
   `prd-to-tasks` and `task-approval` know this PRD's tasks originated from a scan
   rather than a human request, so don't omit or move it.
2. A short summary of what was scanned and the three lenses used.
3. One section per finding, each written the way a human would write a PRD item: a
   short title, the concrete problem, the concrete proposed fix, and why it's worth
   doing (this "why" is what `prd-to-tasks` will carry forward into each task's
   `rationale` field — write it for a reader who wasn't the one who found the issue).

### 5. Stop for human review
Do not hand this off to `prd-to-tasks` yourself. Print a short summary (count of
findings per lens) and tell the user to review `PRD-audit.md`, then run
`taskloop plan PRD-audit.md` (or invoke `prd-to-tasks` on it directly) once satisfied —
same review step a hand-written PRD would get, not a shortcut around it.

## What this skill must never do
- Never modify implementation code, tests, or any file other than the `PRD-audit*.md`
  it writes.
- Never write or modify `tasks.json` — turning findings into tasks is `prd-to-tasks`'s
  job, and it happens only after a human has read this draft.
- Never invent a finding to pad out a category — an empty lens is fine; a fabricated one
  isn't.
- Never omit the `<!-- generated-by: repo-audit -->` marker line — it's the only signal
  downstream skills have for tagging these tasks' `source` correctly.
