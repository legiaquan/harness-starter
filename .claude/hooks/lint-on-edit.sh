#!/usr/bin/env bash
# .claude/hooks/lint-on-edit.sh — PostToolUse hook for Edit|MultiEdit|Write (check right after an edit).
# Checks only the file just edited, fast (a few seconds at most). Error → exit 2: stderr goes to Claude to fix now,
# before the mistake spreads to other files. Tools that aren't installed are skipped, not enforced.
set -euo pipefail

# Without jq the file path would read as empty and nothing would be checked: fail closed instead.
# A lib that does not load (syntax error, missing file) would leave every check empty: fail closed.
lib_fail() { echo "Blocked by .claude/hooks/lint-on-edit.sh: .claude/hooks/lib/$1 did not load (bash -n it), so this hook fails closed." >&2; exit 2; }
# shellcheck source-path=SCRIPTDIR source=lib/require-jq.sh
source "${BASH_SOURCE[0]%/*}/lib/require-jq.sh" || lib_fail require-jq.sh
require_jq lint-on-edit.sh
input=$(cat)
file=$(jq -r '.tool_input.file_path // empty' <<<"$input")
if [ -z "$file" ] || [ ! -f "$file" ]; then exit 0; fi

have() { command -v "$1" >/dev/null 2>&1; }

fail() {
  echo "Problems after editing $file:" >&2
  echo "$1" >&2
  exit 2
}

case "$file" in
  *.py)
    if have ruff; then
      out=$(ruff check --quiet "$file" 2>&1) || fail "$out"
      out=$(ruff format --check --quiet "$file" 2>&1) || fail "Not formatted, run: ruff format $file"
    fi
    ;;
  *.sh)
    if have shellcheck; then
      out=$(shellcheck "$file" 2>&1) || fail "$out"
    fi
    ;;
  *.json)
    out=$(jq empty "$file" 2>&1) || fail "Invalid JSON: $out"
    ;;
  *.yaml | *.yml)
    if have python3 && python3 -c 'import yaml' 2>/dev/null; then
      out=$(python3 -c 'import sys, yaml; yaml.safe_load(open(sys.argv[1]))' "$file" 2>&1) || fail "Invalid YAML: $out"
    fi
    ;;
esac

exit 0
