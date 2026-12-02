#!/usr/bin/env bash
# .claude/hooks/session-start.sh — SessionStart hook (guide first).
# Whatever this prints to stdout, Claude Code inserts into the context at session start, so the agent
# knows what is in progress without you telling it. Keep the output short: every line here costs tokens every session.
set -euo pipefail

root="${CLAUDE_PROJECT_DIR:-$(pwd)}"
cd "$root"

# Read and discard the JSON on stdin (session_id, source...) so we don't hang when stdin stays open.
if [ ! -t 0 ]; then cat >/dev/null; fi

if [ -f docs/progress.md ]; then
  echo "## docs/progress.md (first 40 lines)"
  head -n 40 docs/progress.md
else
  echo "No docs/progress.md yet. For long-running work, create it to track progress across sessions."
fi

if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  echo
  echo "## Git: branch $(git branch --show-current 2>/dev/null || echo '?')"
  git status --short | head -n 15
fi

exit 0
