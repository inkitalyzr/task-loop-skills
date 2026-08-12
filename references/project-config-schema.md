# project.config.json schema

The only place stack-specific commands are allowed to live. Every other skill and the
orchestrator reads commands from here — none of them hardcode `npm`, `pytest`, `go test`,
or any other tool directly.

```json
{
  "language": "python",
  "test_cmd": "pytest -q",
  "test_single_cmd": "pytest -q {test_file}",
  "typecheck_cmd": "mypy .",
  "build_cmd": null,
  "test_file_convention": "tests/{task_id}.test.py",
  "notes": "monorepo — this config is for the /api subdirectory only"
}
```

## Field meanings

- **language** — detected primary language/framework, informational, used by `test-writer`
  to pick correct syntax and imports.
- **test_cmd** — runs the FULL suite. This is what verification re-runs every iteration,
  independent of anything the agent claims. Must be a single command that exits non-zero
  on any failure.
- **test_single_cmd** — runs one specific test file. `{test_file}` is replaced with the
  path. Used by `test-writer`'s pre-implementation sanity check and by `implementer`'s
  task-specific check. If a stack doesn't easily support running a single file, this can
  fall back to the same value as `test_cmd` — slower, but never wrong.
- **typecheck_cmd** — `null` if the language has no separate typecheck step (e.g. plain
  JS without TypeScript). Verification skips this check entirely if null, rather than
  failing on a missing tool.
- **build_cmd** — `null` if there's no separate build step to verify.
- **test_file_convention** — where new test files go and how they're named. `stack-profile`
  should detect this from the existing test directory's structure rather than assume.
- **notes** — anything a human should know about this config that isn't a command —
  monorepo caveats, non-standard setups, why a command looks unusual.

## Why this file exists

Every skill and script in this system is written once and reused across any codebase.
The only thing that changes per-project is what's in this file. If a command here is
wrong — especially `test_cmd` — every downstream skill trusts it blindly, so this file
is worth a human glance right after `stack-profile` generates it, before `prd-to-tasks`
or the loop ever runs.
