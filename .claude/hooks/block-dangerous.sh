#!/usr/bin/env bash
# .claude/hooks/block-dangerous.sh — PreToolUse hook for Bash (check after, a blocking gate).
# Claude Code sends JSON on stdin, e.g. {"tool_name":"Bash","tool_input":{"command":"..."}}
# exit 2 = block the command; stderr is sent to Claude so it can change approach.
# exit 0 = allow. Add a new pattern to PATTERNS when the lessons log (docs/lessons.md) records a new mistake.
set -euo pipefail

input=$(cat)
cmd=$(jq -r '.tool_input.command // empty' <<<"$input")
[ -z "$cmd" ] && exit 0

# One per line: <ERE regex> @@ <reason sent to Claude>
PATTERNS=(
  'rm[[:space:]]+-[a-zA-Z]*(rf|fr) @@ recursive delete without asking: delete specific files or ask a human'
  'git[[:space:]]+push[^;&|]*(--force|[[:space:]]-f([[:space:]]|$)) @@ force push rewrites history: use a new branch and open a PR'
  'git[[:space:]]+reset[[:space:]]+--hard @@ loses uncommitted changes: make a WIP commit or ask a human'
  'git[[:space:]]+push[^;&|]*[[:space:]](origin[[:space:]]+)?(main|master)([[:space:]]|$) @@ no pushing straight to main: open a PR'
  'DROP[[:space:]]+(TABLE|DATABASE) @@ dropping a table/DB: write a migration and ask a human'
  '(curl|wget)[^;&]*\|[[:space:]]*(ba|z)?sh @@ running a script piped from the network: download it, read it, then run it'
  '(cat|less|more|head|tail|grep|source)[^;&|]*\.env([[:space:]]|$|\.) @@ do not read the .env secrets file'
  'chmod[[:space:]]+(-R[[:space:]]+)?777 @@ chmod 777: grant only the minimum permissions needed'
)

# .env.example holds only variable names and is fine to read: strip it before matching.
check="${cmd//.env.example/}"

for entry in "${PATTERNS[@]}"; do
  re="${entry%% @@ *}"
  reason="${entry#* @@ }"
  if grep -qiE -- "$re" <<<"$check"; then
    echo "Blocked by .claude/hooks/block-dangerous.sh: $reason." >&2
    echo "Command: $cmd" >&2
    exit 2
  fi
done

exit 0
