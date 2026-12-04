#!/usr/bin/env bash
# .claude/hooks/stop-gate.sh — Stop hook (check after): the agent can't stop while its checks are red.
# Agents often say "done" while tests are still red. This hook runs the checks for what THIS branch/worktree changed
# every time the agent tries to stop; red → exit 2, and stderr (the tail of the log) is sent back so it keeps fixing.
# stdin: {"hook_event_name":"Stop","stop_hook_active":false, ...}
# "Changed" = this branch's commits since it left the base branch (merge-base diff) + this worktree's uncommitted and
# untracked files. Another agent's worktree, or new commits on main, never make this agent's gate red.
# Paths are read NUL-separated, so file names with spaces work. Each distinct <dir>|<command> runs at most once.
# A green run is remembered (key: HEAD, the changed paths, the uncommitted diff, untracked contents, this file) in the
# worktree's git dir, so a stop with nothing new since the last green run does not re-run the checks.
# Force a re-run: rm "$(git rev-parse --git-path stop-gate.pass)". Edit only the CONFIG block.
set -uo pipefail

# ============================== CONFIG ==============================
# Quote every entry with SINGLE quotes: inside double quotes bash would run $(...) and expand $VARS now.
# The branch this work merges into: the first ref that exists wins.
BASE_REFS='origin/HEAD origin/main origin/master main master'
# '<changed-path glob>|<dir>|<command>'. A check runs if any changed path matches the glob (relative to the repo root;
# * matches '/'). The command may contain '|'. Keep each one fast: the full suite belongs in CI.
CHECKS=(
  '*|.|scripts/verify.sh --quick'
)
TAIL_LINES=40
# Printed after the red log: how to get green, and where a truly blocked agent records why.
BLOCKED_HINT='Make them green, or if you are truly blocked, write the blocker in docs/progress.md and then stop.'
# 1 = skip the checks when nothing changed since they last passed (0 = run them on every stop).
CACHE_PASS=1
# ============================ END CONFIG ============================

input=$(cat)
# Already blocked once this turn and still red → let it stop, to avoid an endless loop (the agent will report a
# blocker). Read with a plain match first, so a missing jq can never loop the gate forever.
[[ "$input" =~ \"stop_hook_active\"[[:space:]]*:[[:space:]]*true ]] && exit 0
# A lib that does not load (syntax error, missing file) would leave every check empty: fail closed.
lib_fail() { echo "Blocked by .claude/hooks/stop-gate.sh: .claude/hooks/lib/$1 did not load (bash -n it), so this hook fails closed." >&2; exit 2; }
# shellcheck source-path=SCRIPTDIR source=lib/require-jq.sh
source "${BASH_SOURCE[0]%/*}/lib/require-jq.sh" || lib_fail require-jq.sh
require_jq stop-gate.sh
[[ "$(jq -r '.stop_hook_active // false' <<<"$input")" == "true" ]] && exit 0

self="$(cd "${BASH_SOURCE[0]%/*}" && pwd)/${BASH_SOURCE[0]##*/}"
root="${CLAUDE_PROJECT_DIR:-$(pwd)}"
cd "$root" || exit 0

changed=()
untracked=()
in_git=0
if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  in_git=1
  add_paths() { while IFS= read -r -d '' p; do changed+=("$p"); done; }
  if git rev-parse -q --verify 'HEAD^{commit}' >/dev/null; then
    base=""
    for r in $BASE_REFS; do
      if git rev-parse -q --verify "$r^{commit}" >/dev/null; then base="$r"; break; fi
    done
    if [[ -n "$base" ]] && mb="$(git merge-base HEAD "$base" 2>/dev/null)"; then
      add_paths < <(git diff -z --name-only --no-renames "$mb" HEAD --)
    fi
    add_paths < <(git diff -z --name-only --no-renames HEAD --)
  else
    add_paths < <(git ls-files -z --cached)
  fi
  while IFS= read -r -d '' p; do untracked+=("$p"); done < <(git ls-files -z --others --exclude-standard)
  changed+=("${untracked[@]+"${untracked[@]}"}")
  # Nothing changed on this branch or in this worktree → nothing to check.
  (( ${#changed[@]} )) || exit 0
fi

# The pass cache: only in a git worktree with a HEAD. The key covers everything a check could read from the repo.
key=""; pass_file=""
if (( in_git && CACHE_PASS )) && git rev-parse -q --verify 'HEAD^{commit}' >/dev/null; then
  pass_file="$(git rev-parse --git-path stop-gate.pass 2>/dev/null)"
  key="$({
    git rev-parse HEAD
    git hash-object -- "$self"
    printf '%s\0' "${changed[@]}"
    git diff --binary HEAD --
    for p in "${untracked[@]+"${untracked[@]}"}"; do printf '%s\0' "$p"; git hash-object -- "$p" 2>/dev/null; done
  } | git hash-object --stdin)"
  [[ -n "$key" && -f "$pass_file" && "$(cat "$pass_file")" == "$key" ]] && exit 0
fi

log=$(mktemp)
trap 'rm -f "$log"' EXIT
failed=0
report=""
ran=$'\n'
for entry in "${CHECKS[@]}"; do
  glob="${entry%%|*}"; rest="${entry#*|}"
  dir="${rest%%|*}"; cmd="${rest#*|}"
  [[ "$ran" == *$'\n'"$dir|$cmd"$'\n'* ]] && continue
  hit=$(( ! in_git ))
  for p in "${changed[@]+"${changed[@]}"}"; do
    # shellcheck disable=SC2053 # intentional glob match
    [[ "$p" == $glob ]] && { hit=1; break; }
  done
  (( hit )) || continue
  ran+="$dir|$cmd"$'\n'
  # A check script the project doesn't have yet (e.g. no scripts/verify.sh) is skipped, not a reason to block forever.
  first="${cmd%% *}"
  [[ "$first" == */* && ! -x "$dir/$first" ]] && continue
  if ! (cd "$dir" && bash -c "$cmd") >"$log" 2>&1; then
    failed=1
    report+=$'\n'"✗ (cd $dir && $cmd) — last $TAIL_LINES lines:"$'\n'"$(tail -n "$TAIL_LINES" "$log")"$'\n'
  fi
done

if (( failed )); then
  [[ -n "$pass_file" ]] && rm -f "$pass_file"
  printf 'Stop gate: your checks are still red, you can not stop yet.%s\n' "$report" >&2
  echo "$BLOCKED_HINT" >&2
  exit 2
fi
[[ -n "$key" ]] && printf '%s\n' "$key" >"$pass_file" 2>/dev/null
exit 0
