#!/usr/bin/env bash
# .claude/hooks/stop-gate.sh — Stop hook (check after): the agent can't stop while verify.sh is red.
# Agents often say "done" while tests are still red. This hook runs scripts/verify.sh every time the agent
# tries to stop; red → exit 2, and stderr (the tail of the log) is sent back so the agent keeps fixing.
# stdin: {"hook_event_name":"Stop","stop_hook_active":false, ...}
set -euo pipefail

input=$(cat)

# Already blocked once this turn and still red → let it stop, to avoid an endless loop (the agent will report a blocker).
if [ "$(jq -r '.stop_hook_active // false' <<<"$input")" = "true" ]; then
  exit 0
fi

root="${CLAUDE_PROJECT_DIR:-$(pwd)}"
cd "$root"

# Nothing changed since the last commit → no need to run again.
if git rev-parse --is-inside-work-tree >/dev/null 2>&1 && [ -z "$(git status --porcelain)" ]; then
  exit 0
fi

[ -x scripts/verify.sh ] || exit 0

log=$(mktemp)
trap 'rm -f "$log"' EXIT
if ! scripts/verify.sh --quick >"$log" 2>&1; then
  echo "scripts/verify.sh is still red, you can't stop yet. Last 40 lines:" >&2
  tail -n 40 "$log" >&2
  echo "Make it green, or if you are truly blocked, write the blocker in docs/progress.md and then stop." >&2
  exit 2
fi

exit 0
