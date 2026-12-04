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
# One per line: <ERE regex> @@ <reason sent to Claude>. Matched case-insensitively against the whole command, and
# against each command segment's words after quote removal (also inside bash -c, eval and $( )), so quotes hide nothing.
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
SECRET_PATH_RE='(^|[/:])(\.env(\.[a-z0-9_-]+)*~?|[a-z0-9_.-]+\.(pem|key|p12|pfx|jks|keystore)|id_(rsa|dsa|ecdsa|ed25519)|secrets/.+|\.aws/credentials|\.netrc|\.npmrc)$'
SECRET_OK_CMDS='ls test [ stat'
SECRET_OK_GIT='status check-ignore ls-files'
# An unquoted glob (cat certs/*.pem, cat .env*) is expanded by the shell into file names: it counts as naming a secret
# file when it matches one of these names. A quoted glob is a pattern (grep -n '*.pem' .gitignore) and stays allowed.
SECRET_SAMPLES='.env .env.local .env.production .npmrc x.pem x.key x.p12 x.pfx x.jks x.keystore id_rsa id_dsa id_ecdsa id_ed25519'
# ============================ END CONFIG ============================

# A lib that does not load (syntax error, missing file) would leave every check empty: fail closed.
lib_fail() { echo "Blocked by .claude/hooks/block-dangerous.sh: .claude/hooks/lib/$1 did not load (bash -n it), so this hook fails closed." >&2; exit 2; }
# shellcheck source-path=SCRIPTDIR source=lib/require-jq.sh
source "${BASH_SOURCE[0]%/*}/lib/require-jq.sh" || lib_fail require-jq.sh
require_jq block-dangerous.sh
# shellcheck source-path=SCRIPTDIR source=lib/shell-words.sh
source "${BASH_SOURCE[0]%/*}/lib/shell-words.sh" || lib_fail shell-words.sh
# shellcheck source-path=SCRIPTDIR source=lib/hits.sh
source "${BASH_SOURCE[0]%/*}/lib/hits.sh" || lib_fail hits.sh
# The awk programs in lib/shell-words.sh fail on their own (an awk error is not a bash error): probe once, and check
# that stripping printed something.
[[ "$(shell_words <<<'a "b c"' 2>/dev/null)" == $'W\tL\ta\nW\tL\tb c\nS' ]] || lib_fail shell-words.sh
cmd="$(jq -r '.tool_input.command // empty')"
[[ -z "$cmd" ]] && exit 0
# The body of a heredoc that only text consumers read (git commit -F - <<'EOF', cat <<'EOF' > notes.md) is text, not a
# command; a body fed to a shell or interpreter is kept (lib/shell-words.sh, fails closed).
run="$(strip_heredoc_bodies <<<"$cmd")" && [[ -n "$run" ]] || lib_fail shell-words.sh

block() {
  log_hit block-dangerous "$*"
  echo "Blocked by .claude/hooks/block-dangerous.sh: $*." >&2
  echo "Command: $cmd" >&2
  exit 2
}

for entry in "${PATTERNS[@]}"; do
  re="${entry%% @@ *}"
  grep -qiE -- "$re" <<<"$run" && block "${entry#* @@ }"
done

lower() { tr '[:upper:]' '[:lower:]' <<<"$1"; }
is_protected() { [[ " $PROTECTED_BRANCHES " == *" $1 "* ]]; }
NO_VERIFY="skipping git hooks (--no-verify / commit -n) bypasses the gate: fix what the hook reports instead"

# Git is checked on the words the shell will see (lib/shell-words.sh), one command segment at a time: quotes
# (git push origin "main"), backslash-newlines, upper-case config keys and the text of -m messages can't hide anything.
check_hooks_path() {
  local v="${1#./}"
  [[ -z "$v" || " $ALLOWED_HOOKS_PATHS " == *" $v "* ]] && return 0
  block "core.hooksPath=$v would skip the repo's git hooks: fix what the hook reports instead"
}
# check_commit <args after `commit`>: --no-verify / -n, never the text of a message (-m "fix the -n flag").
check_commit() {
  local w j c
  while (( $# )); do
    w="$1"; shift
    case "$w" in
      --) break ;;
      --no-verify) block "$NO_VERIFY" ;;
      --message | --file | --template | --author | --date | --reuse-message | --reedit-message | --fixup | --squash | --cleanup | --trailer | --pathspec-from-file) shift ;;
      --*) ;;
      -?*)
        for (( j = 1; j < ${#w}; j++ )); do
          c="${w:j:1}"
          case "$c" in
            n) block "$NO_VERIFY" ;;
            m | F | C | c | t) (( j == ${#w} - 1 )) && shift; break ;; # the value is attached or the next word
            u | S) break ;;                                           # optional attached value (-uno, -Skey)
          esac
        done
        ;;
    esac
  done
}
# check_push <args after `push`>: force, --mirror/--all, protected destinations, and a push that names no branch while
# the current branch is protected (git push, git push origin, git push -o ci.skip origin, git push -u origin HEAD).
check_push() {
  local w j c tags=0 pos=() ref dst cur
  while (( $# )); do
    w="$1"; shift
    case "$w" in
      --no-verify) block "$NO_VERIFY" ;;
      --mirror) block "git push --mirror overwrites every ref on the remote, protected branches included: push one branch and open a PR" ;;
      --all | --branches) block "git push --all pushes every local branch, protected ones included: push one branch and open a PR" ;;
      --force | --force=* | --force-with-lease | --force-with-lease=* | --force-if-includes) block "force push rewrites history: use a new branch and open a PR" ;;
      --tags) tags=1 ;;
      -o | --push-option | --repo | --receive-pack | --exec) shift ;;
      --*) ;;
      -?*)
        for (( j = 1; j < ${#w}; j++ )); do
          c="${w:j:1}"
          case "$c" in
            f) block "force push rewrites history: use a new branch and open a PR" ;;
            o) (( j == ${#w} - 1 )) && shift; break ;;
          esac
        done
        ;;
      +*) block "a +refspec force-pushes and rewrites history: use a new branch and open a PR" ;;
      *) pos+=("$w") ;;
    esac
  done
  for ref in "${pos[@]:1}"; do
    ref="${ref#+}"; dst="${ref##*:}"; dst="${dst#refs/heads/}"
    is_protected "$dst" && block "no pushing straight to ${dst}: push a branch and open a PR"
  done
  (( tags && ${#pos[@]} <= 1 )) && return 0 # git push --tags [remote] pushes tags only
  cur="$(git -C "${CLAUDE_PROJECT_DIR:-$(pwd)}" branch --show-current 2>/dev/null || true)"
  [[ -n "$cur" ]] && is_protected "$cur" || return 0
  if (( ${#pos[@]} <= 1 )) || [[ ${#pos[@]} -eq 2 && ( "${pos[1]}" == HEAD || "${pos[1]}" == @ ) ]]; then
    block "you are on ${cur}: this push would update ${cur}. Create a branch (git switch -c <name>), push it and open a PR"
  fi
}
# check_config <args after `config`>: core.hooksPath (any case: git keys ignore case) set elsewhere or unset.
check_config() {
  local unset=0 k a=("$@")
  for (( k = 0; k < ${#a[@]}; k++ )); do
    case "${a[k]}" in --unset | --unset-all | unset) unset=1; continue ;; esac
    if [[ "$(lower "${a[k]}")" == core.hookspath ]]; then
      (( unset )) && block "unsetting core.hooksPath switches off the repo's git hooks: keep them on"
      check_hooks_path "${a[k + 1]:-}"
      return 0
    fi
  done
}
# check_git <words of one segment>
check_git() {
  local a=("$@") n=$# i=0 w sub="" kv k
  while (( i < n )); do
    w="${a[i]}"
    if [[ "$w" =~ ^[A-Za-z_][A-Za-z0-9_]*= ]]; then i=$((i + 1)); continue; fi
    case "${w##*/}" in env | command | exec | nohup | time | nice | sudo) i=$((i + 1)); continue ;; esac
    break
  done
  (( i < n )) && [[ "${a[i]##*/}" == git ]] || return 0
  i=$((i + 1))
  while (( i < n )); do
    w="${a[i]}"
    case "$w" in
      -c)
        kv="${a[i + 1]:-}"; k="$(lower "${kv%%=*}")"
        if [[ "$k" == core.hookspath ]]; then
          [[ "$kv" == *=* ]] || block "git -c core.hooksPath changes the repo's git hooks"
          check_hooks_path "${kv#*=}"
        fi
        i=$((i + 2)) ;;
      -C | --git-dir | --work-tree | --namespace | --config-env) i=$((i + 2)) ;;
      -*) i=$((i + 1)) ;;
      *) sub="$w"; i=$((i + 1)); break ;;
    esac
  done
  case "$sub" in
    commit) check_commit "${a[@]:i}" ;;
    push) check_push "${a[@]:i}" ;;
    config) check_config "${a[@]:i}" ;;
    reset) for w in "${a[@]:i}"; do [[ "$w" == --hard ]] && block "git reset --hard loses uncommitted changes: make a WIP commit or ask a human"; done ;;
    *) for w in "${a[@]:i}"; do [[ "$w" == --no-verify ]] && block "$NO_VERIFY"; done ;;
  esac
  return 0
}
# check_nested <text> <depth>: a command inside a word (bash -c "...", eval "...", "$(...)", `...`) is a command too.
check_nested() {
  local text="$1" depth="$2" kind flag word ws=()
  (( depth > 3 )) && return 0
  text="${text//\$(/(}"
  while IFS=$'\t' read -r kind flag word; do
    if [[ "$kind" == S ]]; then
      check_words "$depth" "${ws[@]+"${ws[@]}"}"; ws=()
    else ws+=("${word//$'\002'/$'\n'}"); fi
  done < <(shell_words <<<"$text")
  check_words "$depth" "${ws[@]+"${ws[@]}"}"
}
# check_words <depth> <words...>: PATTERNS on the segment's words after quote removal (rm -r'f', wrangler "deploy",
# bash -c 'x "y"'), the git checks, then the commands nested in its words.
check_words() {
  local depth="$1" k c0="" entry joined; shift
  (( $# )) || return 0
  joined="$*"
  for entry in "${PATTERNS[@]}"; do
    grep -qiE -- "${entry%% @@ *}" <<<"$joined" && block "${entry#* @@ }"
  done
  check_git "$@"
  local a=("$@")
  for (( k = 0; k < ${#a[@]}; k++ )); do
    [[ "$k" == 0 || "${a[k - 1]}" =~ ^[A-Za-z_][A-Za-z0-9_]*= ]] && [[ ! "${a[k]}" =~ ^[A-Za-z_][A-Za-z0-9_]*= ]] && [[ -z "$c0" ]] && c0="${a[k]##*/}"
    # shellcheck disable=SC2016 # a literal $( in the word
    if [[ "${a[k]}" == *'$('* || "${a[k]}" == *'`'* ]]; then check_nested "${a[k]//\`/;}" $((depth + 1)); fi
    case "$c0" in
      sh | bash | zsh | dash | ksh) [[ "${a[k]}" =~ ^-[a-z]*c$ ]] && check_nested "${a[k + 1]:-}" $((depth + 1)) ;;
      eval) (( k > 0 )) && check_nested "${a[k]}" $((depth + 1)) ;;
    esac
  done
}

# Variables: a segment of NAME=value words only (after export/declare/local/readonly/typeset) is remembered, so
# `v=.env.local; cat $v` reads as `cat .env.local`. Two parallel arrays: bash 3.2 (macOS) has no associative arrays.
var_n=(); var_v=()
remember_vars() {
  local w k=0
  (( $# )) || return 0
  case "$1" in export | declare | local | readonly | typeset) shift ;; esac
  (( $# )) || return 0
  for w in "$@"; do [[ "$w" =~ ^[A-Za-z_][A-Za-z0-9_]*= ]] || return 0; done
  for w in "$@"; do var_n+=("${w%%=*}"); var_v+=("${w#*=}"); done
  return "$k"
}
expand_vars() {
  local w="$1" k re guard
  for (( k = ${#var_n[@]} - 1; k >= 0; k-- )); do
    re="^(.*)[\$](\{${var_n[k]}\}|${var_n[k]})([^A-Za-z0-9_].*)?$"
    guard=0
    while [[ "$w" =~ $re ]] && (( guard++ < 10 )); do w="${BASH_REMATCH[1]}${var_v[k]}${BASH_REMATCH[3]}"; done
  done
  printf '%s' "$w"
}
# Secrets, per shell segment (split at unquoted ; & | && || and newlines) and per word, after the shell's quote,
# backslash and brace handling: `cat .env.local; echo`, `cat $'.env.local'`, `cat .env.lo\cal`, `cat .env.{local,x}` and
# `cat .ENV.LOCAL` all name .env.local. The message of git commit/tag (-m) and gh (--body/--title/--notes) is text, not
# a file read: `git commit -m "mention .env.local"` is allowed. `git commit -F .env` is not.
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
# end_segment: a segment is complete. Remember its variables, expand the ones it uses, run the git checks on it in this
# shell (block exits), then the secret check in a subshell that prints the names it saw.
end_segment() {
  local k h
  if (( ${#seg_w[@]} )); then
    remember_vars "${seg_w[@]}"
    for (( k = 0; k < ${#seg_w[@]}; k++ )); do
      [[ "${seg_w[k]}" == *'$'* ]] && seg_w[k]="$(expand_vars "${seg_w[k]}")"
    done
    check_words 0 "${seg_w[@]}"
  fi
  h="$(check_segment)" || exit 2 # block() ran in the subshell; its message is already on stderr
  all_hits+="$h"; seg_w=(); seg_f=()
}
set -f # globs in the command must stay text, never expand against this directory
all_hits=""
seg_w=(); seg_f=()
while IFS=$'\t' read -r kind flag word; do
  if [[ "$kind" == S ]]; then end_segment; else seg_w+=("${word//$'\002'/$'\n'}"); seg_f+=("$flag"); fi
done < <(shell_words <<<"$run")
end_segment
set +f
# A name can reach a reader in another segment through command substitution, xargs or find -exec.
if [[ -n "$all_hits" ]] && grep -Eq '\$\(|`|\bxargs\b|-exec' <<<"$run"; then
  block "$(why_secret "$(head -n 1 <<<"$all_hits")")"
fi

exit 0
