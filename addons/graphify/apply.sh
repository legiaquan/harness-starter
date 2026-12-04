#!/usr/bin/env bash
# addons/graphify/apply.sh — fits graphify (code knowledge graph) into the harness. Run from the repo root, after
# `graphify claude install --project` (and `graphify antigravity install` for Antigravity), or instead of their
# instruction parts. Idempotent: a second run changes nothing. It never installs graphify itself.
#   1. the "## graphify" sections graphify writes into CLAUDE.md and AGENTS.md move out: the rules live in
#      .claude/rules/graphify.md (Claude) and .agents/rules/graphify.md (Antigravity), counted in the context budget;
#      AGENTS.md keeps one pointer line. A .claude/CLAUDE.md holding only graphify's skill trigger is removed.
#   2. raw `graphify hook-guard ...` hooks in .claude/settings.json are replaced by .claude/hooks/graphify-guard.sh
#      (does nothing where graphify is not installed; never --strict), with its selftest cases.
#   3. graphify-out/ is gitignored (graph.json included: every machine builds its own) and .graphifyignore keeps
#      secrets and large binaries out of what graphify sends to a model.
# Usage: addons/graphify/apply.sh [--from <dir of this addon>]
set -euo pipefail
src="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
[[ "${1:-}" == --from ]] && src="$(cd "${2:?--from needs a directory}" && pwd)"
command -v jq >/dev/null || { echo "graphify/apply.sh: jq is required" >&2; exit 1; }
[[ -f .claude/settings.json && -f .claude/hooks/selftest.cases ]] || { echo "graphify/apply.sh: set up the harness first" >&2; exit 1; }

# drop_section <file>: remove a "## graphify" section (heading to the next "## " heading or EOF), then trailing blanks.
drop_section() {
  [[ -f "$1" ]] || return 0
  awk '/^## graphify[[:space:]]*$/ { skip = 1; next } skip && /^## / { skip = 0 } !skip' "$1" |
    sed -e :a -e '/^\n*$/{$d;N;ba' -e '}' >"$1.new"
  mv "$1.new" "$1"
}

# 1. instructions
mkdir -p .claude/rules
cp "$src/.claude/rules/graphify.md" .claude/rules/graphify.md
if [[ -d .agents ]]; then mkdir -p .agents/rules && cp "$src/.agents/rules/graphify.md" .agents/rules/graphify.md; fi
drop_section CLAUDE.md
drop_section AGENTS.md
# shellcheck disable=SC2016 # literal backticks: Markdown code spans
POINTER='Code knowledge graph (graphify): rules in `.claude/rules/graphify.md` (Claude) and `.agents/rules/graphify.md` (other agents).'
if [[ -f AGENTS.md ]] && ! grep -qF "$POINTER" AGENTS.md; then printf '\n%s\n' "$POINTER" >>AGENTS.md; fi
if [[ -f .claude/CLAUDE.md ]] && head -n 1 .claude/CLAUDE.md | grep -q '^# graphify'; then rm .claude/CLAUDE.md; fi

# 2. hooks
mkdir -p .claude/hooks
cp "$src/.claude/hooks/graphify-guard.sh" .claude/hooks/graphify-guard.sh && chmod +x .claude/hooks/graphify-guard.sh
jq --slurpfile add "$src/graphify-hooks.json" '
  def raw: (.command // "") | test("^graphify[[:space:]]+hook-guard");
  .hooks = ((.hooks // {}) | with_entries(.value |= (map(.hooks |= map(select(raw | not))) | map(select(.hooks | length > 0)))))
  | reduce ($add[0].hooks | to_entries[]) as $e (.;
      .hooks[$e.key] = ((.hooks[$e.key] // []) as $cur
        | $cur + [$e.value[] | select(.hooks[0].command as $c | any($cur[].hooks[]; .command == $c) | not)]))
  | .hooks |= with_entries(select(.value | length > 0))' .claude/settings.json >.claude/settings.json.new
mv .claude/settings.json.new .claude/settings.json
{
  echo "# --- graphify addon: start (addons/graphify/apply.sh)"
  cat "$src/graphify.cases"
  echo "# --- graphify addon: end"
} >.claude/hooks/graphify.block.tmp
awk 'index($0, "# --- graphify addon: start") == 1 { skip = 1 } !skip { print } skip && index($0, "# --- graphify addon: end") == 1 { skip = 0 }' \
  .claude/hooks/selftest.cases | sed -e :a -e '/^\n*$/{$d;N;ba' -e '}' >.claude/hooks/selftest.cases.new
{ cat .claude/hooks/selftest.cases.new; echo; cat .claude/hooks/graphify.block.tmp; } >.claude/hooks/selftest.cases
rm .claude/hooks/selftest.cases.new .claude/hooks/graphify.block.tmp

# 3. what graphify may read and what git keeps
touch .gitignore
grep -qxF 'graphify-out/' .gitignore || printf '%s\n' 'graphify-out/' >>.gitignore
touch .graphifyignore
while IFS= read -r l; do grep -qxF -- "$l" .graphifyignore || printf '%s\n' "$l" >>.graphifyignore; done <"$src/.graphifyignore"

echo "graphify addon applied: rule files, guarded hooks ($(grep -c 'graphify-guard' .claude/settings.json) wired), graphify-out/ ignored."
echo "Next: .claude/hooks/selftest.sh && scripts/check-harness.sh"
