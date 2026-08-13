#!/usr/bin/env bash
#
# install.sh - one-command installer for task-loop.
#
# What this does:
#   1. Copies all five task-loop skills into Claude Code's skills directory,
#      so they don't have to be downloaded or placed by hand one at a time.
#   2. Copies the shared reference files each skill depends on alongside them.
#   3. Copies the orchestrator scripts (taskloop, ralph.sh, verify.sh, etc.)
#      to a directory on the user's PATH, so `taskloop` works from any
#      project folder afterward.
#
# Usage (from a cloned copy of this repo):
#   ./install.sh
#
# Usage (one-liner, once this is hosted, e.g. on GitHub):
#   curl -fsSL https://raw.githubusercontent.com/<org>/<repo>/main/install.sh | bash

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SKILLS_SRC="$REPO_ROOT"
CLAUDE_SKILLS_DIR="$HOME/.claude/skills"
BIN_DIR="$HOME/.local/bin"

SKILLS=(stack-profile prd-to-tasks test-writer implementer reporter)

echo "Installing task-loop..."
echo

# 1. Install skills, each with the shared references/ folder copied alongside it
mkdir -p "$CLAUDE_SKILLS_DIR"
for skill in "${SKILLS[@]}"; do
  src="$SKILLS_SRC/$skill"
  if [[ ! -d "$src" ]]; then
    echo "  Warning: expected $src, not found. Skipping $skill." >&2
    continue
  fi

  dest="$CLAUDE_SKILLS_DIR/$skill"
  mkdir -p "$dest"
  cp "$src/SKILL.md" "$dest/SKILL.md"

  if [[ -d "$SKILLS_SRC/references" ]]; then
    mkdir -p "$dest/references"
    cp "$SKILLS_SRC/references/"*.md "$dest/references/" 2>/dev/null || true
  fi

  echo "  Installed skill: $skill"
done

# 2. Install orchestrator scripts onto the user's PATH
mkdir -p "$BIN_DIR"
ORCH_SRC="$SKILLS_SRC/orchestrator"
if [[ -d "$ORCH_SRC" ]]; then
  cp "$ORCH_SRC/taskloop" "$BIN_DIR/taskloop"
  cp "$ORCH_SRC/ralph.sh" "$BIN_DIR/ralph.sh"
  cp "$ORCH_SRC/verify.sh" "$BIN_DIR/verify.sh"
  cp "$ORCH_SRC/prompt_template.md" "$BIN_DIR/prompt_template.md"
  cp "$ORCH_SRC/dashboard.html" "$BIN_DIR/dashboard.html"

  # run_agent.sh is special: if the user already has one (e.g. a real Claude
  # Code invocation they configured by hand), never overwrite it. Only install
  # the stub if nothing is there yet.
  if [[ -f "$BIN_DIR/run_agent.sh" ]]; then
    echo "  Skipped run_agent.sh: an existing one was found at $BIN_DIR/run_agent.sh and was left untouched."
  else
    cp "$ORCH_SRC/run_agent.sh" "$BIN_DIR/run_agent.sh"
    chmod +x "$BIN_DIR/run_agent.sh"
  fi

  chmod +x "$BIN_DIR/taskloop" "$BIN_DIR/ralph.sh" "$BIN_DIR/verify.sh"
  echo "  Installed orchestrator to $BIN_DIR"
else
  echo "  Warning: expected $ORCH_SRC, not found. Orchestrator not installed." >&2
fi

# 3. Make sure the bin directory is actually on PATH going forward
if [[ ":$PATH:" != *":$BIN_DIR:"* ]]; then
  echo
  echo "  Note: $BIN_DIR is not yet on your PATH."
  for rc in "$HOME/.zshrc" "$HOME/.bashrc"; do
    if [[ -f "$rc" ]] && ! grep -qs "added by task-loop installer" "$rc"; then
      printf '\nexport PATH="%s:$PATH" # added by task-loop installer\n' "$BIN_DIR" >> "$rc"
      echo "  Added $BIN_DIR to PATH in ${rc#"$HOME"/}"
    fi
  done
  echo "  Restart your terminal, or run: export PATH=\"$BIN_DIR:\$PATH\""
fi

echo
echo "Done. Next steps:"
echo "  1. Edit $BIN_DIR/run_agent.sh and replace the stub with your real"
echo "     Claude Code invocation."
echo "  2. From any project: taskloop init"
echo "  2. From any project: taskloop init"
