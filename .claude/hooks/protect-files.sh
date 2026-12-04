#!/usr/bin/env bash
# .claude/hooks/protect-files.sh — PreToolUse hook for Edit|MultiEdit|Write (and Read at the strict level).
# Stops the agent from touching secret or generated files. A rule in AGENTS.md can be forgotten;
# a hook always runs. stdin: {"tool_name":"Edit","tool_input":{"file_path":"/abs/path", ...}}
set -euo pipefail

# Without jq the file path would read as empty and every edit would pass: fail closed instead.
# A lib that does not load (syntax error, missing file) would leave every check empty: fail closed.
lib_fail() { echo "Blocked by .claude/hooks/protect-files.sh: .claude/hooks/lib/$1 did not load (bash -n it), so this hook fails closed." >&2; exit 2; }
# shellcheck source-path=SCRIPTDIR source=lib/require-jq.sh
source "${BASH_SOURCE[0]%/*}/lib/require-jq.sh" || lib_fail require-jq.sh
require_jq protect-files.sh
# shellcheck source-path=SCRIPTDIR source=lib/hits.sh
source "${BASH_SOURCE[0]%/*}/lib/hits.sh" || lib_fail hits.sh
input=$(cat)
file=$(jq -r '.tool_input.file_path // .tool_input.path // empty' <<<"$input")
[ -z "$file" ] && exit 0

root="${CLAUDE_PROJECT_DIR:-$(pwd)}"
rel="${file#"$root"/}"
base=$(basename -- "$file")

block() {
  log_hit protect-files "$1"
  echo "Not allowed to edit/read $rel: $1 (blocked by .claude/hooks/protect-files.sh)." >&2
  exit 2
}

case "$base" in
  # Committed templates (.env.example/.sample/.template) hold only variable names: always allowed.
  .env.example | .env.sample | .env.template) ;;
  .env | .env.*) block "secrets file, use .env.example to record variable names" ;;
  *.pem | *.key | *.p12 | *.pfx | *.jks | *.keystore | id_rsa | id_dsa | id_ecdsa | id_ed25519) block "private key" ;;
  .npmrc) block "registry config with auth tokens, use .npmrc.example for the settings" ;;
esac

case "$rel" in
  secrets/* | */secrets/*) block "secrets directory" ;;
  .git/*) block "git internals, use git commands" ;;
  bot/knowledge/index/*) block "generated index, rerun the index command instead of editing by hand" ;;
  package-lock.json | uv.lock | poetry.lock) block "generated lockfile, use the package manager" ;;
esac

exit 0
