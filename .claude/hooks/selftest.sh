#!/usr/bin/env bash
# .claude/hooks/selftest.sh — self-test for this repo's hooks: feeds fake hook JSON and checks each exit code.
# Run by scripts/verify.sh and the CI job "harness". A hook without a case fails scripts/check-harness.sh.
# Usage: .claude/hooks/selftest.sh   (runs every case in .claude/hooks/selftest.cases)
# Case format ('#' comments; separate with TABs instead of '|' when a value contains '|'):
#   <expected-exit>|<hook script>|<kind>|<value>|<label>
#   kind: file     → {"tool_input":{"file_path":"<repo>/<value>"}}
#         cmd      → {"tool_input":{"command":"<value>"}}
#         cmd-nl   → like cmd, each literal \n in <value> becomes a newline (multi-line commands, heredocs)
#         stop     → {"stop_hook_active":<value>}   (value: true|false)
#         main-cmd → like cmd, with CLAUDE_PROJECT_DIR = a throwaway git repo whose current branch is main
#         nojq-<kind> → like <kind> (file|cmd|stop), but the hook runs with a PATH that has bash and a few core tools
#                    and no jq: every hook that reads JSON must fail closed (.claude/hooks/lib/require-jq.sh)
#         badlib-<kind> → like <kind>, but the hook runs from a copy of .claude/hooks whose lib/*.sh files all start
#                    with a syntax error: a hook whose lib does not load must fail closed (exit 2), never check nothing
set -uo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cases="$root/.claude/hooks/selftest.cases"
[[ -f "$cases" ]] || { echo "missing $cases" >&2; exit 1; }
command -v jq >/dev/null || { echo "selftest: jq is required" >&2; exit 1; }

# Blocks during the self-test are not real hits: keep them out of .claude/logs/hook-hits.jsonl.
export HARNESS_HITS_LOG="${HARNESS_HITS_LOG:-off}"
pass=0; fail=0
while IFS= read -r line || [[ -n "$line" ]]; do
  [[ -z "${line// /}" || "$line" == \#* ]] && continue
  if [[ "$line" == *$'\t'* ]]; then sep=$'\t'; else sep='|'; fi
  IFS="$sep" read -r want hook kind value label <<<"$line"
  run_path="$PATH"; project_dir="$root"; tmp_dir=""; hooks_dir="$root/.claude/hooks"
  if [[ "$kind" == badlib-* ]]; then
    kind="${kind#badlib-}"; tmp_dir="$(mktemp -d)"
    cp -R "$hooks_dir" "$tmp_dir/hooks" && hooks_dir="$tmp_dir/hooks"
    for f in "$hooks_dir"/lib/*.sh; do { echo 'fi'; cat "$f"; } >"$f.tmp" && mv "$f.tmp" "$f"; done
  elif [[ "$kind" == nojq-* ]]; then
    kind="${kind#nojq-}"; tmp_dir="$(mktemp -d)"
    for tool in bash cat git grep sed tr head dirname basename mktemp rm; do
      p="$(command -v "$tool")" && ln -s "$p" "$tmp_dir/$tool"
    done
    run_path="$tmp_dir"
  elif [[ "$kind" == main-cmd ]]; then
    kind=cmd; tmp_dir="$(mktemp -d)"
    git -C "$tmp_dir" init -q && git -C "$tmp_dir" symbolic-ref HEAD refs/heads/main
    project_dir="$tmp_dir"
  fi
  case "$kind" in
    file) json="$(jq -cn --arg p "$root/$value" '{tool_input:{file_path:$p}}')" ;;
    cmd) json="$(jq -cn --arg c "$value" '{tool_input:{command:$c}}')" ;;
    cmd-nl) json="$(jq -cn --arg c "${value//\\n/$'\n'}" '{tool_input:{command:$c}}')" ;;
    stop) json="$(jq -cn --argjson a "$value" '{hook_event_name:"Stop",stop_hook_active:$a}')" ;;
    *) echo "  FAIL  bad kind '$kind' in: $line"; fail=$((fail + 1)); continue ;;
  esac
  out="$(cd "$project_dir" && printf '%s' "$json" | CLAUDE_PROJECT_DIR="$project_dir" PATH="$run_path" "$hooks_dir/$hook" 2>&1)"
  got=$?
  [[ -n "$tmp_dir" ]] && rm -rf "$tmp_dir"
  if [[ "$got" == "$want" ]]; then
    pass=$((pass + 1)); printf '  ok    exit=%s  %-20s %s\n' "$got" "$hook" "${label:-$value}"
  else
    fail=$((fail + 1)); printf '  FAIL  exit=%s want=%s  %-20s %s\n' "$got" "$want" "$hook" "${label:-$value}"
    printf '%s\n' "$out" | head -n 6 | sed 's/^/        │ /'
  fi
done <"$cases"

echo "selftest: $pass passed, $fail failed"
(( fail == 0 ))
