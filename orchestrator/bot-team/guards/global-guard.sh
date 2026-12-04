#!/bin/bash
# global-guard.sh: shared PreToolUse hook for every bot and worker of a team (matchers: Bash, and the MCP servers that
# can change real infrastructure, e.g. mcp__cloudflare__.*). Wire it in the team's Claude profile settings.json, so it
# also covers repos without a harness. Blocks irreversible commands. Exit 2 = blocked (reason on stderr), 0 = allowed.
# Fail closed: no jq or perl, unreadable input, a config with a placeholder left, a lib that does not load, or a
# checker error blocks.
# Rules: bash-check.pl (Bash) and mcp-check.pl (Cloudflare MCP). Heredoc bodies are removed first by
# strip_heredoc_bodies from lib/shell-words.sh, the same code as the repo harness's bash guard. Selftest: selftest.sh.
# Team settings: guard.conf next to this file (copy guard.conf.example; KEY=VALUE, read, never sourced) or
# $BOT_GUARD_CONF; the environment wins over the file. The live guard = these files + the team's private guard.conf.
# Writes to protection/rulesets/collaborators are allowed only from BOT_GUARD_REVIEW_DIR (the review bot's home);
# BOT_GUARD_BYPASS from anywhere else is refused and logged.
# Every block is logged to $BOT_GUARD_DIR/hits.jsonl: time, hook, rule, action. Never the command text.
# Install: guards/ plus the harness's .claude/hooks/lib/shell-words.sh in guards/lib/ (or BOT_GUARD_LIB=<its path>).

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ASK="This command is blocked by the team's shared guard because it cannot be undone. Ask the lead or the owner first; do not work around it."
fail_closed() { echo "global-guard: $1 (fail closed). $ASK" >&2; exit 2; }

CONF="${BOT_GUARD_CONF:-$HERE/guard.conf}"
if [ -f "$CONF" ]; then
  while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in ''|'#'*) continue ;; esac
    k="${line%%=*}"; v="${line#*=}"
    case "$k" in
      BOT_GUARD_DIR|BOT_GUARD_REVIEW_DIR|BOT_GUARD_TEXT_CLIS|BOT_GUARD_CLI_VARS|BOT_GUARD_LIB|BOT_GUARD_MCP_DELETE_ALLOW) ;;
      *) fail_closed "unknown key '$k' in $CONF" ;;
    esac
    v="${v#\"}"; v="${v%\"}"
    case "$v" in *'<'*'>'*) fail_closed "$CONF still has a placeholder for $k" ;; esac
    # shellcheck disable=SC2016 # a literal $HOME/ at the start of a value
    case "$v" in '~'/*) v="$HOME/${v#\~/}" ;; '$HOME/'*) v="$HOME/${v#\$HOME/}" ;; esac
    [ -n "${!k+x}" ] || export "$k=$v"
  done <"$CONF"
fi
GUARD_DIR="${BOT_GUARD_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}/bot-guard}"
HITS="$GUARD_DIR/hits.jsonl"

command -v jq >/dev/null 2>&1 || fail_closed "jq is missing, so every command is blocked"
command -v perl >/dev/null 2>&1 || fail_closed "perl is missing"

INPUT="$(cat)"
TOOL="$(printf '%s' "$INPUT" | jq -r '.tool_name // empty' 2>/dev/null)" || fail_closed "cannot read the hook input"
CWD="$(printf '%s' "$INPUT" | jq -r '.cwd // empty')"

log_hit() { # $1 rule, $2 action. No command text: a command may contain a secret. Never through a symlink.
  mkdir -p "$GUARD_DIR" 2>/dev/null
  if [ -L "$GUARD_DIR" ] || [ -L "$HITS" ]; then echo "global-guard: the hit log is a symlink; not written" >&2; return; fi
  jq -cn --arg ts "$(date -u +%Y-%m-%dT%H:%M:%SZ)" --arg rule "$1" --arg action "$2" \
    '{ts:$ts,hook:"global-guard",rule:$rule,action:$action}' >>"$HITS" 2>/dev/null
}
block() { # $1 rule, $2 reason
  log_hit "$1" block
  echo "global-guard [$1]: $2. $ASK" >&2
  exit 2
}
apply() { # checker output lines: LOG rule action / BLOCK rule reason
  local kind rule rest
  while IFS=$'\t' read -r kind rule rest; do
    case "$kind" in
      LOG) log_hit "$rule" "$rest" ;;
      BLOCK) block "$rule" "$rest" ;;
    esac
  done <<<"$1"
}

case "$TOOL" in
  # search/docs/whoami/submit_feedback only read the spec, docs or identity; they can't call the API.
  mcp__cloudflare__search|mcp__cloudflare__docs|mcp__cloudflare__whoami|mcp__cloudflare__submit_feedback) exit 0 ;;
  mcp__cloudflare__*)
    code="$TOOL $(printf '%s' "$INPUT" | jq -r '.tool_input.code // (.tool_input | tostring)')"
    out="$(printf '%s' "$code" | perl "$HERE/mcp-check.pl")" || block guard-error "mcp-check failed"
    apply "$out"
    exit 0 ;;
  Bash) ;;
  *) exit 0 ;;
esac

CMD="$(printf '%s' "$INPUT" | jq -r '.tool_input.command // empty')"
[ -n "$CMD" ] || exit 0

# The shared lib: BOT_GUARD_LIB, next to the guard (installed), or the harness templates (this repo's layout).
LIB=""
for c in "${BOT_GUARD_LIB:-}" "$HERE/lib/shell-words.sh" "$HERE/../../../.claude/hooks/lib/shell-words.sh"; do
  if [ -n "$c" ] && [ -f "$c" ]; then LIB="$c"; break; fi
done
[ -n "$LIB" ] || block guard-error "lib/shell-words.sh not found: copy the harness's .claude/hooks/lib/shell-words.sh to guards/lib/"
# shellcheck source-path=SCRIPTDIR source=../../../.claude/hooks/lib/shell-words.sh
source "$LIB" || block guard-error "lib/shell-words.sh did not load"
declare -F strip_heredoc_bodies shell_words >/dev/null || block guard-error "lib/shell-words.sh did not load"
[ "$(shell_words <<<'a "b c"' 2>/dev/null)" = "$(printf 'W\tL\ta\nW\tL\tb c\nS')" ] || block guard-error "lib/shell-words.sh does not work"

# Heredoc bodies only text consumers read are text; the coordinator CLI's message commands count as text consumers.
export HEREDOC_TEXT_CMDS="cat tee echo printf true wc head tail grep sort uniq jq ${BOT_GUARD_TEXT_CLIS:-}"
RUN="$(strip_heredoc_bodies <<<"$CMD")" && [ -n "$RUN" ] || block guard-error "the heredoc scan failed"
out="$(printf '%s' "$RUN" | GUARD_CWD="$CWD" perl "$HERE/bash-check.pl")" || block guard-error "bash-check failed"
apply "$out"
exit 0
