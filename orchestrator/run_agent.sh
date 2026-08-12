#!/usr/bin/env bash
# Wraps the actual coding agent CLI. Replace the body with your real invocation.
# Must print the agent's full output to stdout, including the final
# <promise>...</promise> line, and exit 0 for a normal agent run (non-zero only
# for an actual crash/timeout, not for a needs_review/blocked result).
#
# Real example (Claude Code, with the task-loop-skills package installed as skills):
#   exec claude -p "$(cat "$1")" --dangerously-skip-permissions

set -euo pipefail
PROMPT_FILE="$1"

exec claude -p "$(cat "$1")" --dangerously-skip-permissions
