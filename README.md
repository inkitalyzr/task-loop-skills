# task-loop

A skill-based, stack-agnostic self-healing loop: give it a natural-language PRD (or let
it scan the codebase and draft one itself), have it break that into tasks you approve
one by one, and it writes tests, implements, and verifies one task at a time, never
trusting its own self-report, and stopping for you the one time it actually matters —
when finishing a task would require changing a test that used to pass.

Tested end to end with a mocked agent — see `orchestrator/` for the scripts that
actually enforce the safety properties below, independent of any particular LLM.

## What's in this package

```
task-loop-skills/
├── stack-profile/SKILL.md      Detects the codebase's stack, writes project.config.json
├── repo-audit/SKILL.md         Scans the codebase itself for UX/cleanliness/efficiency
│                                opportunities, drafts PRD-audit.md -- the alternative
│                                to writing a PRD by hand
├── prd-to-tasks/SKILL.md       PRD.md -> tasks.json, every new task starts "proposed"
│                                (handles first-round and later rounds)
├── task-approval/SKILL.md      The human gate: walks every "proposed" task, records an
│                                explicit approve ("todo") or deny ("rejected") decision
├── test-writer/SKILL.md        Writes one task's test before implementation exists
├── implementer/SKILL.md        Implements against the test, verifies, enforces
│                                old-test immutability, stops on conflict
├── reporter/SKILL.md           Final audit report: pass/fail history + test-integrity check
├── references/
│   ├── tasks-schema.md          tasks.json field reference
│   └── project-config-schema.md project.config.json field reference — the file that
│                                 makes every skill above stack-agnostic
└── orchestrator/
    ├── taskloop                 User-facing CLI: init / plan / approve / run / resume / report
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
   setup expects skills to be installed) so all seven skills are available to Claude Code.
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

taskloop init                       # -> prints the stack-profile command and asks
                                     #    "Run this now? [y/N]" -- say y to run it
                                     #    directly, or decline/Ctrl-C and copy/paste
                                     #    it yourself. Either way: review
                                     #    project.config.json after, esp. test_cmd.

taskloop plan PRD.md                # -> same prompt-then-ask pattern, for prd-to-tasks
                                     #    (review tasks.json before continuing —
                                     #     especially any "supersedes" flags)
                                     #    New tasks land as status "proposed", not
                                     #    "todo" -- they aren't runnable yet.

taskloop plan --audit               # -> no PRD? offers to run repo-audit instead,
                                     #    which scans this codebase for UX / cleaner-
                                     #    code / efficiency opportunities and drafts
                                     #    PRD-audit.md for you to review. Once happy
                                     #    with it: taskloop plan PRD-audit.md

taskloop approve                    # -> offers to start an interactive task-approval
                                     #    session (not a one-shot pass, since it needs
                                     #    real answers from you): walks every "proposed"
                                     #    task, records an explicit approve ("todo") or
                                     #    deny ("rejected") per task. Only approved
                                     #    tasks become eligible for the loop below.

taskloop run --max 30               # starts the loop (always runs directly, no prompt)

taskloop dashboard                  # instructions for the live view
```

`init`/`plan`/`approve`/`report` always print the exact command first, so you can see
(and copy) it either way. If your terminal is interactive and `claude` is on `PATH`,
you'll be asked `Run this now? [y/N]` before anything executes — decline, and it just
sits there printed for you to run yourself, exactly like before this option existed.
Set `TASKLOOP_CLAUDE_BIN` if your coding agent CLI isn't literally called `claude`.

If the loop stops with `stopped_needs_review`, `stopped_blocked`, or `stopped_mismatch`:
read `progress.md` and the relevant task's `notes` in `tasks.json`, decide what to do,
fix it or approve the `supersedes` relationship, then just run `taskloop resume --max 30`
again — there's no special resume state to manage, since everything the loop needs is
already on disk.

If it stops with `stopped_needs_approval`, nothing's wrong — it just means every
remaining task is still `proposed`. Run `taskloop approve`, then `taskloop resume --max 30`.

When done:
```bash
taskloop report                     # -> same prompt-then-ask pattern, for the reporter skill
```

### A second PRD round, later
```bash
taskloop plan PRD-2.md              # prd-to-tasks reads the existing tasks.json + this
                                     # new PRD, namespaces new tasks R2-*, flags any
                                     # genuine conflicts with old R1 tasks via `supersedes`
                                     # -- again, these land as "proposed"
taskloop approve                     # review and decide on the new R2-* tasks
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
- **No task runs without an explicit human approval.** `prd-to-tasks` writes every new
  task as `"proposed"`, whether the PRD was hand-written or drafted by `repo-audit`;
  `ralph.sh`'s `pick_task()` only ever selects `"todo"`/`"test_written"`, so a batch of
  `"proposed"` tasks sits inert — and if a run drains down to nothing but `"proposed"`
  tasks, it stops with `stopped_needs_approval` rather than misreporting `complete`.

## What this package does not include

- An actual working example target project (the earlier TaskFlow API sketch in this
  conversation is a reasonable one to adapt — this package is the reusable skills +
  orchestrator, not a specific codebase to run them on).
- Webhook/Slack notifications — `ralph.sh` has a natural insertion point for this right
  after each iteration's log is written, if you want to add it.
- The actual `claude -p` (or other agent CLI) call — `run_agent.sh` is intentionally a
  stub so this package doesn't assume which agent CLI or invocation flags you use.
