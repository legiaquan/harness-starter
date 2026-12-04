#!/usr/bin/env bash
# orchestrator/apply.sh — adds the orchestrator profile on top of the standalone harness in the current repo. Idempotent: a second run
# changes nothing. Run from the repo root after the standalone harness is in place (.claude/, AGENTS.md, selftest).
#   orchestrator/apply.sh [--prefix '<bot prefix>']... [--from <dir with this overlay>]
# What it does:
#   1. copies .claude/hooks/gh-comment-guard.sh (+ lib/gh_comment_guard.py, fixtures/) into .claude/hooks/
#   2. writes the --prefix list (if given) into the hook's CONFIG block
#   3. wires the hook in .claude/settings.json (PreToolUse, matcher Bash) and adds it to check-harness REQUIRED_HOOKS
#   4. puts the profile's selftest cases into .claude/hooks/selftest.cases (between markers, replaced on re-run)
#   5. puts orchestrator/AGENTS.orchestrator.md into AGENTS.md (between markers, replaced on re-run)
#   6. adds the measurement contract: scripts/check-pr-contract.sh + .github/workflows/pr-contract.yml (bot prefix in
#      the PR title, Co-Authored-By: Claude trailer on every commit)
# Undo: git checkout -- .claude AGENTS.md scripts/check-harness.sh, and delete the copied hook files,
# scripts/check-pr-contract.sh and .github/workflows/pr-contract.yml.
set -euo pipefail

src="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
prefixes=()
while (($#)); do
  case "$1" in
    --prefix)
      p="${2:?--prefix needs a value}"
      # The prefix goes into a single-quoted CONFIG entry and into |-separated selftest cases, and the guard reads a
      # $ or ` as an unreadable expansion: reject those characters before anything is written.
      case "$p" in *[\'\"\|\$\`]* | *$'\n'* | *$'\t'*)
        echo "orchestrator/apply.sh: a prefix may not contain ' \" | \$ \` a tab or a newline: $p" >&2; exit 2 ;;
      esac
      prefixes+=("$p"); shift 2 ;;
    --from) src="$(cd "${2:?--from needs a directory}" && pwd)"; shift 2 ;;
    -h | --help) sed -n '2,12p' "${BASH_SOURCE[0]}"; exit 0 ;;
    *) echo "orchestrator/apply.sh: unknown argument $1" >&2; exit 2 ;;
  esac
done
command -v jq >/dev/null || { echo "orchestrator/apply.sh: jq is required" >&2; exit 1; }
for f in .claude/settings.json .claude/hooks/selftest.cases AGENTS.md; do
  [[ -f "$f" ]] || { echo "orchestrator/apply.sh: $f is missing; set up the standalone harness first" >&2; exit 1; }
done

# 1. hook files
mkdir -p .claude/hooks/lib .claude/hooks/fixtures
cp "$src/.claude/hooks/gh-comment-guard.sh" .claude/hooks/gh-comment-guard.sh
cp "$src/.claude/hooks/lib/gh_comment_guard.py" .claude/hooks/lib/gh_comment_guard.py
cp "$src"/.claude/hooks/fixtures/gh-* .claude/hooks/fixtures/
chmod +x .claude/hooks/gh-comment-guard.sh

# 2. prefixes: the CONFIG block's PREFIXES='...' (multi-line, single-quoted) is replaced, and the example prefix in the
#    selftest cases and fixtures becomes the first one given (so the "allowed" cases still pass).
EXAMPLE_PREFIX='🤖 **[build-bot]**'
first="${prefixes[0]:-$EXAMPLE_PREFIX}"
# subst <file>: the example prefix -> $first (literal text, no regex).
subst() { EX="$EXAMPLE_PREFIX" NEW="$first" awk '{ out = ""; s = $0; while ((i = index(s, ENVIRON["EX"])) > 0) { out = out substr(s, 1, i - 1) ENVIRON["NEW"]; s = substr(s, i + length(ENVIRON["EX"])) } print out s }' "$1"; }
for f in .claude/hooks/fixtures/gh-*; do subst "$f" >"$f.new" && mv "$f.new" "$f"; done
if ((${#prefixes[@]})); then
  list="$(printf '%s\n' "${prefixes[@]}")"
  PREFIX_LIST="$list" awk '
    /^PREFIXES=\047/ { print "PREFIXES=\047" ENVIRON["PREFIX_LIST"] "\047"; skip = ($0 !~ /\047$/ || $0 == "PREFIXES=\047"); next }
    skip { if ($0 ~ /\047$/) skip = 0; next }
    { print }' .claude/hooks/gh-comment-guard.sh >.claude/hooks/gh-comment-guard.sh.new
  cat .claude/hooks/gh-comment-guard.sh.new >.claude/hooks/gh-comment-guard.sh && rm .claude/hooks/gh-comment-guard.sh.new
fi

# 3. settings.json: one PreToolUse Bash entry for the hook; check-harness requires it.
# shellcheck disable=SC2016 # the literal $CLAUDE_PROJECT_DIR, expanded by Claude Code
hook='"$CLAUDE_PROJECT_DIR"/.claude/hooks/gh-comment-guard.sh'
if ! jq -e --arg h "$hook" '[.hooks.PreToolUse[]?.hooks[]?.command] | index($h)' .claude/settings.json >/dev/null; then
  jq --arg h "$hook" '.hooks.PreToolUse = ((.hooks.PreToolUse // []) + [{matcher: "Bash", hooks: [{type: "command", command: $h}]}])' \
    .claude/settings.json >.claude/settings.json.new
  mv .claude/settings.json.new .claude/settings.json
fi
if [[ -f scripts/check-harness.sh ]] && ! grep -q '^REQUIRED_HOOKS=.*gh-comment-guard\.sh' scripts/check-harness.sh; then
  sed -i.bak -E 's/^REQUIRED_HOOKS="([^"]*)"/REQUIRED_HOOKS="\1 gh-comment-guard.sh"/' scripts/check-harness.sh && rm scripts/check-harness.sh.bak
fi

# replace_block <file> <start marker> <end marker> <new block file>: drop the old block, append the new one.
replace_block() {
  awk -v s="$2" -v e="$3" 'index($0, s) == 1 { skip = 1 } !skip { print } skip && index($0, e) == 1 { skip = 0 }' "$1" >"$1.new"
  # one blank line between the file and the block
  sed -e :a -e '/^\n*$/{$d;N;ba' -e '}' "$1.new" >"$1.trim" && rm "$1.new"
  { cat "$1.trim"; echo; cat "$4"; } >"$1" && rm "$1.trim"
}

# 4. selftest cases
{
  echo "# --- orchestrator profile: start (orchestrator/apply.sh; edit orchestrator/.claude/hooks/selftest.orchestrator.cases and re-run)"
  subst "$src/.claude/hooks/selftest.orchestrator.cases"
  echo "# --- orchestrator profile: end"
} >.claude/hooks/selftest.profile-block.tmp
replace_block .claude/hooks/selftest.cases "# --- orchestrator profile: start" "# --- orchestrator profile: end" .claude/hooks/selftest.profile-block.tmp
rm .claude/hooks/selftest.profile-block.tmp

# 5. AGENTS.md
replace_block AGENTS.md "<!-- orchestrator-profile:start" "<!-- orchestrator-profile:end -->" "$src/AGENTS.orchestrator.md"

# 6. measurement contract
mkdir -p scripts .github/workflows
cp "$src/scripts/check-pr-contract.sh" scripts/check-pr-contract.sh && chmod +x scripts/check-pr-contract.sh
cp "$src/.github/workflows/pr-contract.yml" .github/workflows/pr-contract.yml

echo "orchestrator profile applied: hook wired, $(grep -c '^[0-9]' "$src/.claude/hooks/selftest.orchestrator.cases") selftest cases, AGENTS.md block."
echo "Next: .claude/hooks/selftest.sh && scripts/check-harness.sh"
