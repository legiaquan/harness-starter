# shellcheck shell=bash
# .claude/hooks/lib/require-jq.sh — sourced by every hook that reads its JSON input with jq (not a hook itself).
# Without jq every field reads as empty, so a guard written as `jq ... 2>/dev/null` lets EVERYTHING through (fails open).
# This helper makes the hook fail closed instead: exit 2, and the hint on stderr tells Claude how to fix it.
# The self-test kind 'nojq-*' (.claude/hooks/selftest.cases) runs each hook with a PATH that has no jq.
# Usage, first lines of a hook (pure bash, so it works with a minimal PATH):
#   # shellcheck source=lib/require-jq.sh
#   source "${BASH_SOURCE[0]%/*}/lib/require-jq.sh"; require_jq "<hook name>"
require_jq() {
  command -v jq >/dev/null 2>&1 && return 0
  echo "Blocked by .claude/hooks/$1: jq is not installed, so this hook cannot read its input and fails closed." \
    "Install jq (macOS: brew install jq; Debian/Ubuntu: sudo apt-get install -y jq), then retry." >&2
  exit 2
}
