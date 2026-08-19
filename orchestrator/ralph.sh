#!/usr/bin/env bash
#
# ralph.sh — the task-loop driver.
# One task per iteration, fresh agent context each time. Independently re-verifies
# every claimed result via verify.sh before trusting it. Stops (doesn't skip past)
# on needs_review, blocked, or an orchestrator/agent disagreement.
#
# Usage: ./ralph.sh <project_dir> <run_number> [max_iterations]

set -uo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="${1:?usage: ralph.sh <project_dir> <run_number> [max_iterations]}"
RUN_NUM="${2:?usage: ralph.sh <project_dir> <run_number> [max_iterations]}"
MAX_ITERATIONS="${3:-30}"

LOG_DIR="$PROJECT_DIR/logs/run-$RUN_NUM"
STATUS_FILE="$PROJECT_DIR/status.json"
mkdir -p "$LOG_DIR"

write_status() {
  python3 - "$PROJECT_DIR" "$RUN_NUM" "$1" "$2" "$STATUS_FILE" <<'PYEOF'
import json, sys, datetime, os
project_dir, run_num, iteration, state, status_file = sys.argv[1:6]
tasks = json.load(open(os.path.join(project_dir, "tasks.json")))
run_tasks = [t for t in tasks if str(t.get("run")) == str(run_num)]
counts = {}
for t in tasks:
    counts[t["status"]] = counts.get(t["status"], 0) + 1
out = {
    "run": int(run_num),
    "state": state,  # running | idle | complete | stopped_needs_review | stopped_blocked |
                     # stopped_mismatch | stopped_error | stopped_max_iterations | stopped_needs_approval
    "iteration": int(iteration),
    "tasks_total_all_runs": len(tasks),
    "tasks_in_this_run": len(run_tasks),
    "status_counts": counts,
    "updated_at": datetime.datetime.now(datetime.timezone.utc).isoformat().replace("+00:00", "Z"),
}
json.dump(out, open(status_file, "w"), indent=2)
PYEOF
}

# Pick the next task: first (by id order) with status todo or test_written, across all runs
# (so resuming after a fix touches whatever's oldest incomplete, not just this run's tasks).
pick_task() {
  python3 - "$PROJECT_DIR" <<'PYEOF'
import json, sys, os
project_dir = sys.argv[1]
tasks = json.load(open(os.path.join(project_dir, "tasks.json")))
candidates = [t for t in tasks if t["status"] in ("todo", "test_written")]
if not candidates:
    blocked = [t for t in tasks if t["status"] in ("needs_review", "blocked")]
    proposed = [t for t in tasks if t["status"] == "proposed"]
    # needs_review/blocked takes precedence: a human already mid-review on those
    # shouldn't be told to go run approval instead.
    pending_approval = 0 if blocked else len(proposed)
    print(json.dumps({"task": None, "pending_review_count": len(blocked), "pending_approval_count": pending_approval}))
else:
    print(json.dumps({"task": candidates[0], "pending_review_count": 0, "pending_approval_count": 0}))
PYEOF
}

# Continue numbering from whatever's already logged in this run, rather than
# always restarting at 1 and overwriting the iteration that caused a prior stop.
existing_max=0
for f in "$LOG_DIR"/iteration-*.json; do
  [[ -e "$f" ]] || continue
  n=$(basename "$f" .json)
  n=${n#iteration-}
  n=$((10#$n))  # force base-10, avoids octal misparse on e.g. "008"
  (( n > existing_max )) && existing_max=$n
done

iteration=$existing_max
local_count=0
write_status "$iteration" "idle"

while (( local_count < MAX_ITERATIONS )); do
  local_count=$((local_count + 1))
  iteration=$((iteration + 1))
  iter_id=$(printf "%03d" "$iteration")

  pick_result="$(pick_task)"
  task_json="$(python3 -c "import json,sys; d=json.loads(sys.argv[1]); print(json.dumps(d['task']))" "$pick_result")"
  pending_review="$(python3 -c "import json,sys; d=json.loads(sys.argv[1]); print(d['pending_review_count'])" "$pick_result")"
  pending_approval="$(python3 -c "import json,sys; d=json.loads(sys.argv[1]); print(d['pending_approval_count'])" "$pick_result")"

  if [[ "$task_json" == "null" ]]; then
    if [[ "$pending_review" -gt 0 ]]; then
      write_status "$iteration" "stopped_needs_review"
      echo "Stopped: no runnable tasks left, but $pending_review task(s) need human review (needs_review/blocked). See tasks.json."
      exit 3
    fi
    if [[ "$pending_approval" -gt 0 ]]; then
      write_status "$iteration" "stopped_needs_approval"
      echo "Stopped: no runnable tasks left, but $pending_approval task(s) are still 'proposed' and awaiting human approval. Run 'taskloop approve'."
      exit 5
    fi
    write_status "$iteration" "complete"
    echo "Run $RUN_NUM complete: all tasks done. Run the reporter skill for the audit report."
    exit 0
  fi

  task_id="$(python3 -c "import json,sys; print(json.loads(sys.argv[1])['id'])" "$task_json")"
  task_title="$(python3 -c "import json,sys; print(json.loads(sys.argv[1])['title'])" "$task_json")"
  task_criteria="$(python3 -c "import json,sys; print(json.loads(sys.argv[1])['acceptance_criteria'])" "$task_json")"
  task_status="$(python3 -c "import json,sys; print(json.loads(sys.argv[1])['status'])" "$task_json")"
  supersedes="$(python3 -c "import json,sys; print(json.loads(sys.argv[1]).get('supersedes') or '')" "$task_json")"

  write_status "$iteration" "running"

  supersedes_note=""
  if [[ -n "$supersedes" ]]; then
    supersedes_note="This task is pre-approved to modify the test for $supersedes (its supersedes field). No other old test may be touched."
  fi

  prompt_file="$(mktemp)"
  python3 - "$SCRIPT_DIR/prompt_template.md" "$task_id" "$task_title" "$task_criteria" \
    "$task_status" "$supersedes_note" "$prompt_file" <<'PYEOF'
import sys
template_path, task_id, title, criteria, status, supersedes_note, out_path = sys.argv[1:8]
text = open(template_path).read()
for k, v in [("{{TASK_ID}}", task_id), ("{{TASK_TITLE}}", title),
             ("{{TASK_ACCEPTANCE_CRITERIA}}", criteria), ("{{TASK_STATUS}}", status),
             ("{{SUPERSEDES_NOTE}}", supersedes_note)]:
    text = text.replace(k, v)
open(out_path, "w").write(text)
PYEOF

  started_at=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
  start_ts=$(date +%s)

  agent_output=$("$SCRIPT_DIR/run_agent.sh" "$prompt_file" 2>&1)
  agent_exit=$?
  rm -f "$prompt_file"

  ended_at=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
  duration=$(( $(date +%s) - start_ts ))

  # --- Independent re-verification. Never trust the agent's self-report. ---
  verify_json="$("$SCRIPT_DIR/verify.sh" "$PROJECT_DIR")"
  verify_exit=$?

  commit_hash=$(cd "$PROJECT_DIR" && git rev-parse --short HEAD 2>/dev/null || echo "none")

  promise="unknown"
  for p in COMPLETE CONTINUE NEEDS_REVIEW BLOCKED; do
    if grep -q "<promise>$p</promise>" <<< "$agent_output"; then promise="$p"; fi
  done

  # Cross-check: what did the agent actually set this task's status to?
  post_status="$(python3 -c "
import json
tasks = json.load(open('$PROJECT_DIR/tasks.json'))
t = next((t for t in tasks if t['id'] == '$task_id'), None)
print(t['status'] if t else 'missing')
")"

  mismatch=""
  if [[ "$post_status" == "done" && "$verify_exit" -ne 0 ]]; then
    mismatch="agent_claimed_done_but_verification_failed"
    python3 -c "
import json
path = '$PROJECT_DIR/tasks.json'
tasks = json.load(open(path))
for t in tasks:
    if t['id'] == '$task_id':
        t['status'] = 'blocked'
        t['notes'] = 'orchestrator override: verification failed after agent marked done - ' + t.get('notes', '')
json.dump(tasks, open(path, 'w'), indent=2)
"
    post_status="blocked"
  fi

  verify_json_file="$(mktemp)"; printf '%s' "$verify_json" > "$verify_json_file"
  agent_output_file="$(mktemp)"; printf '%s' "$agent_output" > "$agent_output_file"
  python3 - "$LOG_DIR/iteration-$iter_id.json" "$iteration" "$task_id" "$started_at" "$ended_at" \
    "$duration" "$agent_exit" "$commit_hash" "$promise" "$post_status" "$mismatch" \
    "$agent_output_file" "$verify_json_file" <<'PYEOF'
import json, sys
(log_path, iteration, task_id, started_at, ended_at, duration, agent_exit,
 commit_hash, promise, post_status, mismatch, output_path, verify_path) = sys.argv[1:14]
agent_output = open(output_path).read()
try:
    verify_result = json.load(open(verify_path))
except Exception:
    verify_result = {"error": "verify.sh output was not valid JSON"}
entry = {
    "iteration": int(iteration),
    "task_id": task_id,
    "started_at": started_at,
    "ended_at": ended_at,
    "duration_seconds": int(duration),
    "agent_exit_code": int(agent_exit),
    "verify_result": verify_result,
    "promise_signal": promise,
    "post_status": post_status,
    "orchestrator_mismatch": mismatch or None,
    "commit": commit_hash,
    "agent_output_tail": "\n".join(agent_output.splitlines()[-40:]),
}
json.dump(entry, open(log_path, "w"), indent=2)
PYEOF
  rm -f "$agent_output_file" "$verify_json_file"
  echo "$iteration" >> "$LOG_DIR/manifest.txt"

  echo "[iter $iter_id] task=$task_id agent_exit=$agent_exit verify_exit=$verify_exit promise=$promise post_status=$post_status commit=$commit_hash"

  if [[ -n "$mismatch" ]]; then
    write_status "$iteration" "stopped_mismatch"
    echo "Stopped: agent claimed $task_id done but independent verification failed. Overridden to 'blocked'. Review logs/run-$RUN_NUM/iteration-$iter_id.json."
    exit 4
  fi

  if [[ "$promise" == "NEEDS_REVIEW" || "$promise" == "BLOCKED" ]]; then
    write_status "$iteration" "stopped_needs_review"
    echo "Stopped: $task_id needs human review before continuing. See progress.md and tasks.json."
    exit 3
  fi

  if [[ "$agent_exit" -ne 0 && "$promise" == "unknown" ]]; then
    write_status "$iteration" "stopped_error"
    echo "Stopped: agent exited $agent_exit with no promise signal. See logs/run-$RUN_NUM/iteration-$iter_id.json."
    exit 1
  fi

  write_status "$iteration" "running"
done

write_status "$iteration" "stopped_max_iterations"
echo "Stopped: hit max iterations ($MAX_ITERATIONS). Review logs/run-$RUN_NUM/ and resume if appropriate."
exit 2
