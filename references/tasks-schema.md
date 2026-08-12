# tasks.json schema

A single flat array of task objects. Every skill in this system reads and writes
this same file — never a per-skill copy.

```json
[
  {
    "id": "R1-T4",
    "title": "Finish JWT auth middleware",
    "acceptance_criteria": "Missing/invalid token -> 401. Valid token -> req.user attached. Expired token -> 401 with error code TOKEN_EXPIRED.",
    "acceptance_test": "tests/R1-T4.test.js",
    "status": "todo",
    "supersedes": null,
    "notes": "",
    "run": 1
  }
]
```

## Field meanings

- **id** — `R<run number>-T<task number>`, e.g. `R1-T4`, `R2-T1`. Namespaced by run so a
  second PRD round never collides with the first. Never reused, never renumbered.
- **title** — short, human-scannable. Not the acceptance criteria.
- **acceptance_criteria** — the specific, checkable definition of done for this task, in
  plain language. This is what `test-writer` turns into an actual test file. If this field
  is vague ("handle errors gracefully"), the test built from it will be vague too — precision
  here is the single highest-leverage thing a human reviewing `tasks.json` can improve.
- **acceptance_test** — path to the test file. Written by `test-writer`, one file per task.
  Once written, this file is read-only to every other task's iteration.
- **status** — one of:
  - `todo` — not started
  - `test_written` — test-writer has run, test exists and was confirmed to fail pre-implementation
  - `done` — implementer verified task test + full suite both pass
  - `needs_review` — implementer determined finishing this task requires changing a
    previously-passing test. Stopped, not failed. A human must resolve this before the loop
    continues on this task.
  - `blocked` — implementer tried and could not pass verification after reasonable effort
    (distinct from needs_review — this is "I couldn't do it," not "I need permission to
    change something").
- **supersedes** — `null`, or the `id` of an earlier task this one is deliberately changing
  the behavior of. Only ever set during planning (`prd-to-tasks`), and only after a human
  has reviewed and approved the conflict — never set implicitly by `implementer` mid-run.
  When set, the implementer is permitted to modify that one specific old test for this one
  task, and no other.
- **notes** — one-line summary filled in by `implementer` on completion, or the specific
  blocker if `needs_review`/`blocked`.
- **run** — which PRD round produced this task. Used by `reporter` to group results per round.

## Invariants every skill must respect

- Never delete a task. A task that's no longer wanted gets a new task marking it superseded,
  not a deletion — the history stays intact.
- Never renumber an existing id, even across runs.
- Only `prd-to-tasks` creates new task objects. `test-writer` and `implementer` only update
  `status`, `notes`, and `acceptance_test` on existing tasks.
