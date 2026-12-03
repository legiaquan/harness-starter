#!/usr/bin/env bash
# .claude/hooks/block-dangerous.sh — PreToolUse hook for Bash (check after, a blocking gate).
# Claude Code sends JSON on stdin, e.g. {"tool_name":"Bash","tool_input":{"command":"..."}}
# exit 2 = block the command; stderr is sent to Claude so it can change approach. exit 0 = allow.
# Defence in depth only: text matching can be bypassed. Real protection = least-privilege credentials + CI.
# Add a pattern when the lessons log records a new mistake, and a case to .claude/hooks/selftest.cases
# (one blocked command + one safe look-alike). Edit only the CONFIG block.
set -uo pipefail

# ============================== CONFIG ==============================
# Quote every entry with SINGLE quotes: inside double quotes bash would run $(...) and expand $VARS now.
PROTECTED_BRANCHES="main master"
# Allowed values for core.hooksPath (the repo's git hooks); anything else would switch them off.
ALLOWED_HOOKS_PATHS=".githooks .husky"
# One per line: <ERE regex> @@ <reason sent to Claude>. Matched case-insensitively against the whole command.
PATTERNS=(
  'rm[[:space:]]+-[a-zA-Z]*(rf|fr) @@ recursive delete without asking: delete specific files or ask a human'
  'DROP[[:space:]]+(TABLE|DATABASE) @@ dropping a table/DB: write a migration and ask a human'
  '(curl|wget)[^;&]*\|[[:space:]]*(ba|z)?sh @@ running a script piped from the network: download it, read it, then run it'
  'chmod[[:space:]]+(-R[[:space:]]+)?777 @@ chmod 777: grant only the minimum permissions needed'
)
# Secret files. A command segment that names one may only be one of the SECRET_OK commands (an allowlist: a list of
# "readers" is never complete, since keytool, diff, nl, perl, dd ... all read files). Committed templates
# (.example/.sample/.template) never match, so they stay readable. Names are compared in lower case (the default macOS
# filesystem ignores case) after the shell's own quote, backslash and brace handling (lib/shell-words.sh).
SECRET_PATH_RE='(^|[/:])(\.env(\.[a-z0-9_-]+)*~?|[a-z0-9_.-]+\.(pem|key|p12|pfx|jks|keystore)|id_(rsa|dsa|ecdsa|ed25519)|secrets/.+|\.aws/credentials|\.netrc)$'
SECRET_OK_CMDS='ls test [ stat'
SECRET_OK_GIT='status check-ignore ls-files'
# An unquoted glob (cat certs/*.pem, cat .env*) is expanded by the shell into file names: it counts as naming a secret
# file when it matches one of these names. A quoted glob is a pattern (grep -n '*.pem' .gitignore) and stays allowed.
SECRET_SAMPLES='.env .env.local .env.production x.pem x.key x.p12 x.pfx x.jks x.keystore id_rsa id_dsa id_ecdsa id_ed25519'
# ============================ END CONFIG ============================

# shellcheck source-path=SCRIPTDIR source=lib/require-jq.sh
source "${BASH_SOURCE[0]%/*}/lib/require-jq.sh"
require_jq block-dangerous.sh
# shellcheck source-path=SCRIPTDIR source=lib/shell-words.sh
source "${BASH_SOURCE[0]%/*}/lib/shell-words.sh"
cmd="$(jq -r '.tool_input.command // empty')"
[[ -z "$cmd" ]] && exit 0

block() {
  echo "Blocked by .claude/hooks/block-dangerous.sh: $*." >&2
  echo "Command: $cmd" >&2
  exit 2
}

for entry in "${PATTERNS[@]}"; do
  re="${entry%% @@ *}"
  grep -qiE -- "$re" <<<"$cmd" && block "${entry#* @@ }"
done

# git with any global options before the subcommand: git -C dir, git -c k=v, git --git-dir x, git --no-pager ...
GIT='\bgit([[:space:]]+(-[cC][[:space:]]+[^[:space:];&|]+|--(git-dir|work-tree|namespace|exec-path)[[:space:]]+[^[:space:];&|]+|-[^[:space:];&|]+))*[[:space:]]+'
grep -Eq "${GIT}reset\b[^|;&]*--hard" <<<"$cmd" && block "git reset --hard loses uncommitted changes: make a WIP commit or ask a human"

# Skipping git hooks: --no-verify, commit -n (also combined, -anm), core.hooksPath pointed elsewhere or unset.
grep -Eq "\bgit\b[^|;&]*[[:space:]](--no-verify|commit([[:space:]]+[^|;&[:space:]]+)*[[:space:]]+-[a-zA-Z]*n[a-zA-Z]*)([[:space:]=]|$)" <<<"$cmd" \
  && block "skipping git hooks (--no-verify / commit -n) bypasses the gate: fix what the hook reports instead"
if grep -Eq '\bgit\b[^|;&]*core\.hooksPath' <<<"$cmd"; then
  grep -Eq '\bgit\b[^|;&]*--unset(-all)?[[:space:]]+core\.hooksPath' <<<"$cmd" \
    && block "unsetting core.hooksPath switches off the repo's git hooks: keep them on"
  values="$(grep -Eo '\bgit\b[^|;&]*core\.hooksPath(=|[[:space:]]+)[^[:space:]|;&]*' <<<"$cmd" | sed -E 's/.*core\.hooksPath(=|[[:space:]]+)//' || true)"
  while IFS= read -r v; do
    v="${v//[\"\']/}"; v="${v#./}"
    [[ -z "$v" || " $ALLOWED_HOOKS_PATHS " == *" $v "* ]] && continue
    block "core.hooksPath=$v would skip the repo's git hooks: fix what the hook reports instead"
  done <<<"$values"
fi

# git push: checked per `git push ...` segment (cut at | ; &), so `pkill -f x; git push origin feat/x` is not a
# force-push and `git push origin feat/x && git checkout main` is not a push to main.
if grep -Eq "${GIT}push\b" <<<"$cmd"; then
  segs="$(grep -Eo "${GIT}push\b[^|;&]*" <<<"$cmd" | sed -E 's/^.*[[:space:]]push([[:space:]]|$)/push /' || true)"
  grep -Eq '[[:space:]](-[a-zA-Z]*f[a-zA-Z]*|--force[a-z-]*)([[:space:]=]|$)|[[:space:]]\+[^[:space:]]' <<<"$segs" \
    && block "force push rewrites history: use a new branch and open a PR"
  for b in $PROTECTED_BRANCHES; do
    grep -Eq "[[:space:]:+](refs/heads/)?${b}([[:space:]]|$)" <<<"$segs" \
      && block "no pushing straight to ${b}: push a branch and open a PR"
  done
  # A push that names no destination (`git push`, `git push origin`, `git push -u origin HEAD`) pushes the current
  # branch: blocked while that branch is protected.
  root="${CLAUDE_PROJECT_DIR:-$(pwd)}"
  cur="$(git -C "$root" branch --show-current 2>/dev/null || true)"
  if [[ -n "$cur" && " $PROTECTED_BRANCHES " == *" $cur "* ]]; then
    while IFS= read -r seg; do
      [[ -z "$seg" ]] && continue
      read -r -a words <<<"${seg#push}"
      pos=()
      for w in "${words[@]+"${words[@]}"}"; do [[ "$w" == -* ]] || pos+=("$w"); done
      if (( ${#pos[@]} <= 1 )) || [[ ${#pos[@]} -eq 2 && ( "${pos[1]}" == HEAD || "${pos[1]}" == @ ) ]]; then
        block "you are on ${cur}: this push would update ${cur}. Create a branch (git switch -c <name>), push it and open a PR"
      fi
    done <<<"$segs"
  fi
fi

# Secrets, per shell segment (split at unquoted ; & | && || and newlines) and per word, after the shell's quote,
# backslash and brace handling: `cat .env.local; echo`, `cat $'.env.local'`, `cat .env.lo\cal`, `cat .env.{local,x}` and
# `cat .ENV.LOCAL` all name .env.local. The message of git commit/tag (-m) and gh (--body/--title/--notes) is text, not
# a file read: `git commit -m "mention .env.local"` is allowed. `git commit -F .env` is not.
lower() { tr '[:upper:]' '[:lower:]' <<<"$1"; }
# word_hits <G|L> <word>: the secret names a word stands for.
word_hits() {
  local flag="$1" w="$2" a lw base n
  while IFS= read -r a; do
    [[ -z "$a" ]] && continue
    lw="$(lower "$a")"
    if [[ "$flag" == G && "$lw" == *[*?[]* ]]; then
      base="${lw##*/}"
      [[ -n "${base//[*?\[\]]/}" ]] || continue # a bare * or ? names nothing in particular
      for n in $SECRET_SAMPLES; do
        # shellcheck disable=SC2053 # intentional glob match
        if [[ "$n" == $base ]]; then echo "$a"; break; fi
      done
    else
      # The word itself, and the names inside it (python3 -c "open('.env')", if=key.pem, HEAD:.env).
      { echo "$lw"; tr -s " \t'\"()=,<>;|&#\`$" '\n' <<<"$lw"; } | grep -E "$SECRET_PATH_RE" | grep -Ev '\.(example|sample|template)$' || true
    fi
  done < <(if [[ "$flag" == G ]]; then brace_expand "$w"; else printf '%s\n' "$w"; fi)
}
why_secret() { echo "naming a secret file ($1) outside ls/test/stat/git status|check-ignore|ls-files could leak it into the session: use the .example file for names, ask a human for values"; }
# check_segment: words in seg_w/seg_f. Prints the names it mentions (also in text arguments) on stdout; blocks when a
# name is read by a command outside the allowlist.
check_segment() {
  local n=${#seg_w[@]} i=0 k cmd0 sub text="" allowed=0 skip=0 w h read_hits=""
  (( n )) || return 0
  while (( i < n )) && [[ "${seg_w[i]}" =~ ^[A-Za-z_][A-Za-z0-9_]*= ]]; do i=$((i + 1)); done
  (( i < n )) || return 0
  cmd0="${seg_w[i]##*/}"
  [[ " $SECRET_OK_CMDS " == *" $cmd0 "* ]] && allowed=1
  if [[ "$cmd0" == git ]]; then
    k=$((i + 1))
    while (( k < n )) && [[ "${seg_w[k]}" == -* ]]; do
      case "${seg_w[k]}" in -C | -c | --git-dir | --work-tree | --namespace) k=$((k + 2)) ;; *) k=$((k + 1)) ;; esac
    done
    sub="${seg_w[k]:-}"
    [[ " $SECRET_OK_GIT " == *" $sub "* ]] && allowed=1
    [[ "$sub" == commit || "$sub" == tag ]] && text=git
  fi
  [[ "$cmd0" == gh ]] && text=gh
  for (( k = i; k < n; k++ )); do
    w="${seg_w[k]}"
    h="$(word_hits "${seg_f[k]}" "$w")"
    [[ -n "$h" ]] && echo "$h"
    if (( skip )); then skip=0; continue; fi
    case "$text:$w" in
      git:--message | gh:--body | gh:-b | gh:--title | gh:-t | gh:--notes | gh:-n) skip=1; continue ;;
      git:--message=* | gh:--body=* | gh:--title=* | gh:--notes=*) continue ;;
    esac
    if [[ "$text" == git && "$w" =~ ^-[A-Za-z]*m(.*)$ && "$w" != --* ]]; then
      [[ -z "${BASH_REMATCH[1]}" ]] && skip=1
      continue
    fi
    read_hits+="$h"
  done
  if [[ -n "$read_hits" ]] && (( ! allowed )); then block "$(why_secret "$(head -n 1 <<<"$read_hits")")"; fi
  return 0
}
set -f # globs in the command must stay text, never expand against this directory
all_hits=""
seg_w=(); seg_f=()
while IFS=$'\t' read -r kind flag word; do
  if [[ "$kind" == S ]]; then
    h="$(check_segment)" || exit 2 # block() ran in the subshell; its message is already on stderr
    all_hits+="$h"; seg_w=(); seg_f=()
  else
    seg_w+=("$word"); seg_f+=("$flag")
  fi
done < <(shell_words <<<"$cmd")
h="$(check_segment)" || exit 2
all_hits+="$h"
set +f
# A name can reach a reader in another segment through command substitution, xargs or find -exec.
if [[ -n "$all_hits" ]] && grep -Eq '\$\(|`|\bxargs\b|-exec' <<<"$cmd"; then
  block "$(why_secret "$(head -n 1 <<<"$all_hits")")"
fi

exit 0
