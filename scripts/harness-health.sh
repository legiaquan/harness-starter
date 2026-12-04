#!/usr/bin/env bash
# scripts/harness-health.sh — the harness's numbers as one JSON object (stdout), for a scorecard or a team dashboard.
# Data only: no verdicts, no team report. Read only, a second or two, no network.
#   context: always-loaded bytes (CLAUDE.md + @-imports + rules without paths:) vs the cap, rule files over 6 KB
#   selftest: number of cases · hooks: which of the 5 slots are wired · lessons: rules, automated, still prose (open)
#   ci: does CI run verify.sh and the selftest, do the required check names match exactly one job each
#   hook_hits: blocks logged by the hooks (.claude/logs/hook-hits.jsonl), total, last 7 days, per rule
#   starter: .claude/harness.json (version and profile this harness was built from)
# Usage: scripts/harness-health.sh [--pretty]
set -uo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$root" || exit 1
command -v jq >/dev/null || { echo '{"error":"jq is required"}'; exit 1; }
MAX_ALWAYS_BYTES=20480
MAX_RULE_BYTES=6144

has_paths() { [[ "$(head -n 1 "$1")" == "---" ]] && sed -n '2,/^---$/p' "$1" | grep -q '^paths:'; }
always=(); [[ -f CLAUDE.md ]] && always+=(CLAUDE.md)
if [[ -f CLAUDE.md ]]; then
  while IFS= read -r imp; do [[ -f "$imp" ]] && always+=("$imp"); done < <(sed -n 's/^@\([^[:space:]]*\)[[:space:]]*$/\1/p' CLAUDE.md)
fi
over=0
for r in .claude/rules/*.md; do
  [[ -e "$r" ]] || continue
  has_paths "$r" || always+=("$r")
  (( $(wc -c <"$r") > MAX_RULE_BYTES )) && over=$((over + 1))
done
bytes=0
for f in "${always[@]+"${always[@]}"}"; do bytes=$((bytes + $(wc -c <"$f"))); done

cases=0
[[ -f .claude/hooks/selftest.cases ]] && cases="$(grep -cE '^[0-9]+[|	]' .claude/hooks/selftest.cases || true)"

slots='[]'
if jq empty .claude/settings.json 2>/dev/null; then
  slots="$(jq -c '[.hooks // {} | to_entries[] | .key as $e | .value[] | (.matcher // "") as $m
    | if $e == "SessionStart" then "session-start" elif $e == "PreToolUse" and ($m | test("Bash")) then "pre-bash"
      elif $e == "PreToolUse" and ($m | test("Edit|Write")) then "pre-edit" elif $e == "PostToolUse" then "post-edit"
      elif $e == "Stop" then "stop" else empty end] | unique' .claude/settings.json)"
fi

L=.claude/rules/lessons-learned.md
rules=0; automated=0
if [[ -f "$L" ]]; then
  rules="$(grep -cE '^- [0-9]{4}-[0-9]{2}-[0-9]{2} · ' "$L" || true)"
  automated="$(grep -E '^- [0-9]{4}-[0-9]{2}-[0-9]{2} · ' "$L" | grep -cE 'automated: (hook|selftest|test|ci)' || true)"
fi

ci=.github/workflows/ci.yml
runs_verify=false; runs_selftest=false; req=null
if [[ -f "$ci" ]]; then
  grep -Eq 'scripts/verify\.sh' "$ci" && runs_verify=true
  grep -q 'selftest\.sh' "$ci" && runs_selftest=true
  if [[ -f .github/required-checks.txt ]]; then
    req=true
    while IFS= read -r chk || [[ -n "$chk" ]]; do
      [[ -z "${chk// /}" || "$chk" == \#* ]] && continue
      [[ "$(grep -cxF "    name: $chk" "$ci" || true)" == 1 ]] || req=false
    done <.github/required-checks.txt
  fi
fi

hits='{"total":0,"last_7_days":0,"by_rule":{}}'
log="${HARNESS_HITS_LOG:-.claude/logs/hook-hits.jsonl}"
if [[ -s "$log" ]]; then
  since="$(date -u -v-7d +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || date -u -d '7 days ago' +%Y-%m-%dT%H:%M:%SZ)"
  hits="$(jq -sc --arg s "$since" '{total: length, last_7_days: (map(select(.ts >= $s)) | length),
    by_rule: (group_by(.hook + ": " + .rule) | map({key: (.[0].hook + ": " + .[0].rule), value: length}) | from_entries)}' "$log" 2>/dev/null || echo "$hits")"
fi

starter='null'
[[ -f .claude/harness.json ]] && starter="$(jq -c '{version: .starter_version, profile, applied_at}' .claude/harness.json 2>/dev/null || echo null)"

# jq 1.8 rejects --indent=2; without -c, jq pretty-prints with 2 spaces.
fmt=-c; [[ "${1:-}" == --pretty ]] && fmt=-M
jq -n "$fmt" \
  --argjson bytes "$bytes" --argjson cap "$MAX_ALWAYS_BYTES" --argjson files "${#always[@]}" --argjson over "$over" \
  --argjson cases "$cases" --argjson slots "$slots" --argjson rules "$rules" --argjson automated "$automated" \
  --argjson rv "$runs_verify" --argjson rs "$runs_selftest" --argjson req "$req" --argjson hits "$hits" \
  --argjson starter "$starter" '{
    starter: $starter,
    context: {always_loaded_bytes: $bytes, cap: $cap, files: $files, rules_over_cap: $over},
    selftest: {cases: $cases},
    hooks: {slots: $slots},
    lessons: {rules: $rules, automated: $automated, open: ($rules - $automated)},
    ci: {runs_verify: $rv, runs_selftest: $rs, required_checks_match: $req},
    hook_hits: $hits
  }'
