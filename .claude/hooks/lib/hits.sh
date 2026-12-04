# shellcheck shell=bash
# .claude/hooks/lib/hits.sh — sourced by the blocking hooks (not a hook itself): one JSON line per block, so
# scripts/harness-health.sh can count which guards fire. Only the hook, the rule and the time: never the command or
# the file name (either may contain a secret). Log: $HARNESS_HITS_LOG, default .claude/logs/hook-hits.jsonl
# (gitignored); HARNESS_HITS_LOG=off turns it off. The selftest points it at a temp file.
# log_hit <hook> <reason>: the rule is the reason up to its first ':' or '(' (e.g. "force push rewrites history").
log_hit() {
  local log="${HARNESS_HITS_LOG:-${CLAUDE_PROJECT_DIR:-.}/.claude/logs/hook-hits.jsonl}" rule="$2"
  [[ "$log" == off ]] && return 0
  rule="${rule%%:*}"; rule="${rule%%(*}"; rule="${rule//[\"\\]/}"; rule="${rule:0:60}"
  rule="${rule%"${rule##*[![:space:]]}"}"
  mkdir -p "$(dirname "$log")" 2>/dev/null || return 0
  printf '{"ts":"%s","hook":"%s","rule":"%s"}\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$1" "$rule" >>"$log" 2>/dev/null || true
}
