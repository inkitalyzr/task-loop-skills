---
name: stack-profile
description: Use this skill whenever setting up the task-loop system on a codebase for the first time, or when project.config.json is missing or the user asks to (re)detect the project's stack, test commands, or build commands. Detects the language, framework, and the actual commands to run tests, typecheck, and build, then writes project.config.json. This is the skill that makes every other task-loop skill stack-agnostic — run it before prd-to-tasks, test-writer, or implementer are ever used on a new codebase. Trigger on phrases like "set up task-loop here", "initialize this project", "what's the test command for this repo", or any mention of project.config.json.
---

# stack-profile

Detects a codebase's language, framework, and the exact commands to verify it, and writes
`project.config.json`. See `references/project-config-schema.md` (in the task-loop-skills
package) for the exact schema and field meanings.

## Steps

### 1. Detect the language and framework
Look for the standard markers, in this rough priority order, and stop at the first strong
match — don't guess from file extensions alone if a manifest file is present:
- `package.json` → Node/JS/TS. Check `"scripts"` for existing `test`, `typecheck`/`tsc`,
  `build` entries — if they exist, prefer them over inventing new commands.
- `requirements.txt`, `pyproject.toml`, `setup.py` → Python. Check for `pytest.ini`,
  `tox.ini`, or a `[tool.pytest]` section for existing test config.
- `go.mod` → Go. Test command is almost always `go test ./...`.
- `Cargo.toml` → Rust. `cargo test`, `cargo check` for typecheck-equivalent.
- `Gemfile` → Ruby. Look for `rspec` or `minitest` config.
- `pom.xml` / `build.gradle` → Java/Kotlin.
- More than one of these present → likely a monorepo. Ask the user which subdirectory
  this config is for, or write one `project.config.json` per subproject rather than
  guessing which one is "the" project.

### 2. Find the actual test command — don't invent one
Prefer, in order:
1. An existing script/task runner entry (`package.json` scripts, a `Makefile` target,
   a `tox.ini` command) — these reflect what the team actually runs, including any
   flags or environment setup a naive guess would miss.
2. The framework's standard invocation if no explicit script exists (`pytest -q`,
   `go test ./...`).
Never assume a test command that hasn't been confirmed to exist — if genuinely
ambiguous, run a lightweight check (does the command exist / does a quick `--version`
or dry-run succeed) before committing to it, or ask the user directly rather than
writing a guess into a file everything else will trust blindly.

### 3. Find the test file convention
Look at how existing tests are named and organized (e.g. `tests/*.test.js` next to
source, or a mirrored `tests/` tree, or `*_test.go` alongside source files). Record
this as `test_file_convention` using `{task_id}` as the placeholder for where the
task's id should go. If there are no tests yet at all, pick the idiomatic convention
for the detected framework and say so in `notes`.

### 4. Find typecheck and build commands, or confirm they don't apply
Not every stack has a separate typecheck step — plain JavaScript, Python without
`mypy`/`pyright` configured, etc. Set `typecheck_cmd` to `null` in that case rather
than inventing a check that doesn't exist in this project. Same for `build_cmd`.

### 5. Write project.config.json and stop
Write the file per the schema. Do not proceed to planning or implementation — this
skill's job ends here. Print a short summary of what was detected and ask the user to
glance at it, especially `test_cmd`, before moving on — every other skill will trust
this file without re-checking it.

## Common mistakes to avoid
- Don't default to `npm test` just because a `package.json` exists — check what that
  script actually runs; some projects leave it as the default Jest placeholder.
- Don't assume the project root is the repo root in a monorepo — verify which
  directory the commands need to be run from, and record it if it isn't the repo root.
- Don't silently pick a test framework the project doesn't use because it's the most
  common one for the language — use what's actually configured.
