# task-loop

A skill-based, stack-agnostic self-healing loop: give it a natural-language PRD and a
codebase, and it plans, writes tests, implements, and verifies one task at a time,
never trusting its own self-report, and stopping for you the one time it actually
matters — when finishing a task would require changing a test that used to pass.

Tested end to end with a mocked agent — see `orchestrator/` for the scripts that
actually enforce the safety properties below, independent of any particular LLM.

## What's in this package

```
task-loop-skills/
├── stack-profile/SKILL.md      Detects the codebase's stack, writes project.config.json
├── prd-to-tasks/SKILL.md       PRD.md -> tasks.json (handles first-round and later rounds)
├── test-writer/SKILL.md        Writes one task's test before implementation exists
├── implementer/SKILL.md        Implements against the test, verifies, enforces
│                                old-test immutability, stops on conflict
├── reporter/SKILL.md           Final audit report: pass/fail history + test-integrity check
├── references/
│   ├── tasks-schema.md          tasks.json field reference
│   └── project-config-schema.md project.config.json field reference — the file that
│                                 makes every skill above stack-agnostic
└── orchestrator/
    ├── taskloop                 User-facing CLI: init / plan / run / resume / report
    ├── ralph.sh                 The actual loop: picks a task, runs the agent, and —
    │                            critically — independently re-verifies before trusting
    │                            any claimed result
    ├── verify.sh                Runs project.config.json's commands directly; this is
    │                            the ground truth ralph.sh checks agent claims against
    ├── prompt_template.md       Per-task prompt, filled in from tasks.json each iteration
    ├── run_agent.sh             Stub — replace with your actual `claude -p ...` call
    └── dashboard.html           Live visibility: task status, iteration timeline,
                                 per-run history
```

## Setup

1. Copy the `SKILL.md` files (or the whole package, depending on how your Claude Code
   setup expects skills to be installed) so the five skills are available to Claude Code.
2. Edit `orchestrator/run_agent.sh` — replace the stub with your real invocation:
   ```bash
   exec claude -p "$(cat "$1")" --dangerously-skip-permissions
   ```
3. Copy `orchestrator/{taskloop,ralph.sh,verify.sh,prompt_template.md,run_agent.sh,dashboard.html}`
   into whichever project you're running this against (or put `orchestrator/` on your
   `PATH` and reference it from there — either works, the scripts don't assume a location).

## Usage

```bash
cd your-project/

taskloop init                       # -> prints the prompt to run stack-profile
                                     #    (review project.config.json after, esp. test_cmd)

taskloop plan PRD.md                # -> prints the prompt to run prd-to-tasks
                                     #    (review tasks.json before continuing —
                                     #     especially any "supersedes" flags)

taskloop run --max 30               # starts the loop

taskloop dashboard                  # instructions for the live view
```

If the loop stops with `stopped_needs_review`, `stopped_blocked`, or `stopped_mismatch`:
read `progress.md` and the relevant task's `notes` in `tasks.json`, decide what to do,
fix it or approve the `supersedes` relationship, then just run `taskloop resume --max 30`
again — there's no special resume state to manage, since everything the loop needs is
already on disk.

When done:
```bash
taskloop report                     # -> prints the prompt to run the reporter skill
```

### A second PRD round, later
```bash
taskloop plan PRD-2.md              # prd-to-tasks reads the existing tasks.json + this
                                     # new PRD, namespaces new tasks R2-*, flags any
                                     # genuine conflicts with old R1 tasks via `supersedes`
taskloop run --max 30
```

## The safety properties this was built to hold, and how they're tested

- **The orchestrator never trusts the agent's self-report.** `ralph.sh` re-runs
  `verify.sh` independently after every iteration. Confirmed in testing: a mock agent
  that broke the test suite but claimed `done` anyway had its status overridden to
  `blocked` automatically, with the mismatch and the actual failing output captured in
  the iteration log.
- **Old, previously-passing tests are never silently edited.** The `implementer` skill's
  instructions make this a hard stop (`needs_review`), not a judgment call the agent
  makes in the moment — and the `reporter` skill's test-integrity check (`git diff` on
  every pre-existing test file) is the independent confirmation after the fact.
- **Everything needed to resume lives on disk, not in a running process.** Confirmed in
  testing: stopping the loop mid-run, manually editing `tasks.json` to reflect a human
  decision, and calling `ralph.sh` again picked up exactly where it left off with no
  additional state to reconstruct.
- **No stack-specific commands are hardcoded anywhere except `project.config.json`.**
  Every skill and every orchestrator script reads commands from that one file.

## What this package does not include

- An actual working example target project (the earlier TaskFlow API sketch in this
  conversation is a reasonable one to adapt — this package is the reusable skills +
  orchestrator, not a specific codebase to run them on).
- Webhook/Slack notifications — `ralph.sh` has a natural insertion point for this right
  after each iteration's log is written, if you want to add it.
- The actual `claude -p` (or other agent CLI) call — `run_agent.sh` is intentionally a
  stub so this package doesn't assume which agent CLI or invocation flags you use.
