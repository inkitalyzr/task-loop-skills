#!/usr/bin/env bash
# verify.sh — independent re-verification, driven entirely by project.config.json.
# Never trust an agent's claim of "tests pass" — this is what actually checks.
#
# Usage: ./verify.sh <project_dir>
# Exit code: 0 if all applicable checks pass, 1 otherwise.
# Prints a single JSON line to stdout describing what ran and the result of each.

set -uo pipefail
PROJECT_DIR="${1:?usage: verify.sh <project_dir>}"
CONFIG="$PROJECT_DIR/project.config.json"

if [[ ! -f "$CONFIG" ]]; then
  echo '{"error":"project.config.json not found - run stack-profile first"}'
  exit 1
fi

python3 - "$PROJECT_DIR" "$CONFIG" <<'PYEOF'
import json, subprocess, sys, os

project_dir, config_path = sys.argv[1:3]
config = json.load(open(config_path))

def run(cmd):
    if not cmd:
        return None  # not applicable for this stack
    result = subprocess.run(cmd, shell=True, cwd=project_dir,
                             stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    return {"cmd": cmd, "exit_code": result.returncode, "passed": result.returncode == 0,
            "output_tail": "\n".join(result.stdout.splitlines()[-30:])}

results = {
    "typecheck": run(config.get("typecheck_cmd")),
    "full_suite": run(config.get("test_cmd")),
    "build": run(config.get("build_cmd")),
}

all_ok = all(r is None or r["passed"] for r in results.values())
print(json.dumps({"all_passed": all_ok, "results": results}))
sys.exit(0 if all_ok else 1)
PYEOF
