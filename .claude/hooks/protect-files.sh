#!/usr/bin/env bash
# .claude/hooks/protect-files.sh — PreToolUse hook for Edit|MultiEdit|Write (and Read at the strict level).
# Stops the agent from touching secret or generated files. A rule in AGENTS.md can be forgotten;
# a hook always runs. stdin: {"tool_name":"Edit","tool_input":{"file_path":"/abs/path", ...}}
set -euo pipefail

input=$(cat)
file=$(jq -r '.tool_input.file_path // .tool_input.path // empty' <<<"$input")
[ -z "$file" ] && exit 0

root="${CLAUDE_PROJECT_DIR:-$(pwd)}"
rel="${file#"$root"/}"
base=$(basename -- "$file")

block() {
  echo "Not allowed to edit/read $rel: $1 (blocked by .claude/hooks/protect-files.sh)." >&2
  exit 2
}

case "$base" in
  .env | .env.*) [ "$base" = ".env.example" ] || block "secrets file, use .env.example to record variable names" ;;
  *.pem | *.key | *.p12 | id_rsa | id_ed25519) block "private key" ;;
esac

case "$rel" in
  secrets/* | */secrets/*) block "secrets directory" ;;
  .git/*) block "git internals, use git commands" ;;
  bot/knowledge/index/*) block "generated index, rerun the index command instead of editing by hand" ;;
  package-lock.json | uv.lock | poetry.lock) block "generated lockfile, use the package manager" ;;
esac

exit 0
