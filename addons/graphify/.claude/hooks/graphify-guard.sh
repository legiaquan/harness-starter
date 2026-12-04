#!/usr/bin/env bash
# .claude/hooks/graphify-guard.sh — wraps `graphify hook-guard` (graphify addon) for PreToolUse (Bash|Grep, Read|Glob)
# and SessionStart (compact). graphify reads the hook's tool_name/tool_input itself; this wrapper only:
#   - does nothing (exit 0) where graphify is not installed (CI, a fresh machine, a teammate without it);
#   - never passes --strict: a new worktree has no graph yet, and strict mode would block every Read.
# exit 2 from graphify (a block with its hint on stderr) is passed on; anything else is exit 0.
# Selftest: .claude/hooks/selftest.cases ("graphify not installed").
set -uo pipefail
command -v graphify >/dev/null 2>&1 || exit 0
input="$(cat)"
mode="${1:-}"
if [[ -z "$mode" ]]; then
  if [[ "$input" =~ \"hook_event_name\"[[:space:]]*:[[:space:]]*\"SessionStart\" ]]; then mode="compact"
  elif [[ "$input" =~ \"tool_name\"[[:space:]]*:[[:space:]]*\"(Read|Glob)\" ]]; then mode="read"
  else mode="search"; fi
fi
printf '%s' "$input" | graphify hook-guard "$mode"
rc=$?
[[ $rc -eq 2 ]] && exit 2
exit 0
