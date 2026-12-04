#!/usr/bin/env bash
# .claude/hooks/gh-comment-guard.sh — PreToolUse hook for Bash, orchestrator profile (orchestrator/apply.sh installs it).
# Every GitHub text an agent posts through `gh pr|issue comment|create|review` starts with the author's bot prefix, so
# humans and bots can tell who wrote what, and team metrics can count PRs per bot from the titles.
# The body (--body/-b, or --body-file/-F <file>) and, for `create`, the title (--title/-t) must start with a prefix; so must
# the body of a `gh api` POST/PATCH to a comment/review/issue/PR endpoint (-f/-F body=, --input <json>).
# A body the hook cannot read (a $VAR, a command substitution other than a quoted heredoc, `--body-file -`) is blocked:
# write it literally or into a file. Contract: exit 0 = allow; exit 2 = block, stderr explains why to Claude.
# Selftest cases: .claude/hooks/selftest.cases (gh-comment-guard.sh).
set -uo pipefail

# ============================== CONFIG ==============================
# Quote every entry with SINGLE quotes. One prefix per line (newline-separated): one per bot or person who posts from
# this repo. orchestrator/apply.sh --prefix '<prefix>' (repeatable) writes this list. The variation selector U+FE0F after an
# emoji is optional when matching.
PREFIXES='🧭 **[lead]**
🤖 **[build-bot]**
⚙️ **[ops-bot]**
🛡️ **[review-bot]**'
# ============================ END CONFIG ============================

# A lib that does not load (syntax error, missing file) would leave every check empty: fail closed.
lib_fail() { echo "Blocked by .claude/hooks/gh-comment-guard.sh: .claude/hooks/lib/$1 did not load (bash -n it), so this hook fails closed." >&2; exit 2; }
# shellcheck source=/dev/null # lib/require-jq.sh of the base harness (this file is an overlay until applied)
source "${BASH_SOURCE[0]%/*}/lib/require-jq.sh" || lib_fail require-jq.sh
require_jq gh-comment-guard.sh
CMD="$(jq -r '.tool_input.command // empty')"
[[ -z "$CMD" ]] && exit 0
# Fast path: nothing to check unless the command could post text through gh (pr|issue comment|create|review|edit, or
# gh api). Loose on purpose: gh may be a path, quoted (g''h), a variable ($G) or nested (bash -c, $( )), so the word gh
# itself is not required; lib/gh_comment_guard.py decides.
grep -Eq '(pr|issue)[^;&|]*(comment|create|review|edit)|(^|[^A-Za-z])api([^A-Za-z]|$)' <<<"$CMD" || exit 0

PY=/usr/bin/python3
[[ -x "$PY" ]] || PY="$(command -v python3 || true)"
if [[ -z "$PY" ]]; then
  echo "BLOCKED by .claude/hooks/gh-comment-guard.sh: python3 is needed to read the gh command and fails closed. Install python3." >&2
  exit 2
fi

ROOT_DIR="${CLAUDE_PROJECT_DIR:-$(cd "${BASH_SOURCE[0]%/*}/../.." && pwd)}"
GH_CMD="$CMD" GH_PREFIXES="$PREFIXES" GH_ROOT="$ROOT_DIR" exec "$PY" -I "${BASH_SOURCE[0]%/*}/lib/gh_comment_guard.py"
