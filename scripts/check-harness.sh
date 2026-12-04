#!/usr/bin/env bash
# scripts/check-harness.sh — static invariants of the Claude Code harness itself (.claude/, CLAUDE.md, AGENTS.md, CI).
# Fast (a second or two), no network. Run by scripts/verify.sh and the CI job "harness".
# Every rule has a mutation case in scripts/test-check-harness.sh: a broken copy of the harness must fail here.
# When a check fails, fix the harness file; do not loosen the check. Edit only the CONFIG block.
# Usage: scripts/check-harness.sh
set -uo pipefail

# ============================== CONFIG ==============================
# Hooks that must be wired in .claude/settings.json besides the Bash guard (role bash_guard, below), which always must.
REQUIRED_HOOKS=""
# Rule files allowed to load in every session (no `paths:` frontmatter). Every other rule needs `paths:`.
ALWAYS_LOADED_RULES="lessons-learned.md"
# Context budget: CLAUDE.md + the files it @-imports + rules without `paths:`, in bytes (a line cap can be dodged
# with very long lines, a byte cap can't). Each rule file has its own cap.
MAX_ALWAYS_BYTES=20480
MAX_RULE_BYTES=6144
# Agents that judge work (review, QA, grading) need a strong model, like agents that write.
JUDGE_RE='reviewer|qa-evidence|judge|grader|auditor'
# Lethal trifecta: an agent that can write never reads arbitrary outside content. No WebFetch/WebSearch for it, and only
# these MCP servers (context7: curated library docs; playwright: drives your own app, limited by --allowed-origins).
TRUSTED_WRITER_MCP="context7 playwright"
# A preloaded skill (`skills:` in an agent) is injected in full at startup: only short local skills, in bytes.
MAX_PRELOAD_BYTES=6144
# Paths .gitignore must ignore, and committed templates it must NOT ignore.
SECRET_SAMPLES=".env .env.local .env.production secrets/prod.json certs/server.pem certs/server.key id_rsa"
TEMPLATE_SAMPLES=".env.example .env.sample .env.template"
# The two lesson files: the always-loaded rule list and the narrative archive (not auto-loaded).
LESSON_RULES=".claude/rules/lessons-learned.md"
LESSON_ARCHIVE="docs/lessons.md"
# Harness checks that CI (.github/workflows/ci.yml) and scripts/verify.sh must both run, as commands (not in a label).
HARNESS_RUNS=".claude/hooks/selftest.sh scripts/check-harness.sh scripts/test-check-harness.sh scripts/test-stop-gate.sh scripts/test-check-ui-evidence.sh"
# ============================ END CONFIG ============================

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$root" || exit 1
bad=0
fail() { echo "check-harness: $*"; bad=1; }
command -v jq >/dev/null || { echo "check-harness: jq is required" >&2; exit 1; }
# Role files by name. An adopted harness keeps its own names: .claude/harness.json "names" maps a role to its file
# (written by harness-setup when it adopts a repo, also read by scripts/test-check-harness.sh); a role it does not list
# keeps the template's name. Roles: bash_guard, edit_guard (.claude/hooks/), writer, reviewer, planner, readonly, judge
# (.claude/agents/), path_rule (.claude/rules/), ui_evidence (.github/workflows/).
role() { local v; v="$(jq -r --arg k "$1" '.names[$k] // empty' .claude/harness.json 2>/dev/null)"; echo "${v:-$2}"; }
BASH_GUARD="$(role bash_guard block-dangerous.sh)"
REVIEWER=".claude/agents/$(role reviewer reviewer.md)"
fm() { sed -n '2,/^---$/p' "$1"; } # frontmatter of a markdown file that starts with ---
# Captured, not piped into grep -q: under pipefail a grep that stops early can fail the pipe on SIGPIPE.
has_paths() { [[ "$(head -n 1 "$1")" == "---" ]] && grep -q '^paths:' <<<"$(fm "$1")"; }
ci=.github/workflows/ci.yml
uie=".github/workflows/$(role ui_evidence ui-evidence.yml)"
# commands_of <file>: one command per line: indent, a leading "- " and "run:" removed, comment lines and trailing
# " # comments" dropped. runs_cmd <path> <commands>: some command is <path> or ./<path>, alone or with arguments.
commands_of() { sed -E 's/^[[:space:]]*(- )?(run:[[:space:]]*)?//; /^#/d; s/[[:space:]]+#.*$//; s/[[:space:]]+$//' "$1"; }
runs_cmd() { local re="${1//./\\.}"; grep -Eq "^(\./)?${re}([[:space:]].*)?\$" <<<"$2"; }
# job_names <workflow>: one line per job, its name: or, without one, its id (GitHub then names the check by the id).
job_names() {
  awk '/^jobs:/ { j = 1; next }
    j && /^[^[:space:]#]/ { j = 0 }
    j && /^  [A-Za-z0-9_-]+:[[:space:]]*$/ { if (id != "") print (nm != "" ? nm : id); id = $1; sub(/:$/, "", id); nm = ""; next }
    j && id != "" && /^    name:/ { v = $0; sub(/^    name:[[:space:]]*/, "", v); sub(/[[:space:]]+$/, "", v); gsub(/^["\047]|["\047]$/, "", v); nm = v }
    END { if (id != "") print (nm != "" ? nm : id) }' "$1"
}
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

# 1. Context: CLAUDE.md is Claude-specific and imports AGENTS.md (shared by every agent).
[[ -f AGENTS.md ]] || fail "AGENTS.md is missing"
if [[ -L CLAUDE.md || ! -f CLAUDE.md ]]; then
  fail "CLAUDE.md must be a regular file that imports AGENTS.md with an '@AGENTS.md' line (not a symlink)"
else
  grep -Eq '^@AGENTS\.md[[:space:]]*$' CLAUDE.md || fail "CLAUDE.md does not import AGENTS.md ('@AGENTS.md' on its own line)"
fi

# 2. settings.json parses, every hook command points at an executable script, the guards are wired, and secrets
#    are denied to Read while committed templates (.env.example ...) stay readable.
s=.claude/settings.json
if ! jq empty "$s" 2>/dev/null; then
  fail "$s is missing or not valid JSON"
else
  wired="$(jq -r '.hooks // {} | .[] | .[] | .hooks[] | .command' "$s")"
  while IFS= read -r cmd; do
    [[ -z "$cmd" ]] && continue
    # shellcheck disable=SC2016 # the literal "$CLAUDE_PROJECT_DIR"/ prefix as written in settings.json
    path="${cmd//\"\$CLAUDE_PROJECT_DIR\"\//}"; path="${path%% *}"
    [[ -x "$path" ]] || fail "$s hook '$cmd' does not point at an executable file ($path)"
  done <<<"$wired"
  for h in $BASH_GUARD $REQUIRED_HOOKS; do
    grep -qF "/.claude/hooks/$h" <<<"$wired" || fail "$s does not wire .claude/hooks/$h (a guard nobody calls protects nothing)"
  done
  deny="$(jq -r '.permissions.deny // [] | .[]' "$s")"
  grep -qxF 'Read(./.env)' <<<"$deny" || fail "$s no longer denies Read(./.env)"
  for t in $TEMPLATE_SAMPLES; do
    while IFS= read -r pat; do
      [[ "$pat" == Read\(* ]] || continue
      g="${pat#Read(}"; g="${g%)}"; g="${g#./}"; g="${g#\*\*/}"
      # shellcheck disable=SC2053 # intentional glob match
      [[ "$t" == $g ]] && fail "$s deny '$pat' also blocks the committed template $t (agents are told to read it)"
    done <<<"$deny"
  done
fi

# 2b. .gitignore keeps secrets out of git and committed templates in. Checked in a scratch repo, so it works in any
#     checkout (or none). A repo without a .gitignore here (e.g. a template library) skips this check.
if [[ -f .gitignore ]] && command -v git >/dev/null; then
  git init -q "$tmp/gi" && cp .gitignore "$tmp/gi/.gitignore"
  for p in $SECRET_SAMPLES; do
    git -C "$tmp/gi" check-ignore -q --no-index -- "$p" || fail ".gitignore does not ignore $p (secrets must never be committed)"
  done
  for p in $TEMPLATE_SAMPLES; do
    git -C "$tmp/gi" check-ignore -q --no-index -- "$p" && fail ".gitignore ignores the committed template $p (keep templates tracked)"
  done
fi

# 3. Hooks: executable, at least one self-test case each, and a hook that reads JSON with jq fails closed without it.
for h in .claude/hooks/*.sh; do
  [[ -e "$h" ]] || continue
  name="$(basename "$h")"
  [[ "$name" == selftest.sh ]] && continue
  [[ -x "$h" ]] || fail "$h is not executable"
  grep -Eq "^[0-9]+[|	]${name}[|	]" .claude/hooks/selftest.cases 2>/dev/null || fail "$name has no case in .claude/hooks/selftest.cases"
  if grep -Eq '(^|[^A-Za-z_-])jq[[:space:]]' "$h" && ! grep -q '^require_jq ' "$h"; then
    fail "$h reads JSON with jq but does not fail closed (source lib/require-jq.sh; require_jq)"
  fi
done

# 4. Path-scoped rules declare paths; only the listed rules load in every session.
for r in .claude/rules/*.md; do
  [[ -e "$r" ]] || continue
  [[ " $ALWAYS_LOADED_RULES " == *" $(basename "$r") "* ]] && continue
  has_paths "$r" || fail "$r has no 'paths:' frontmatter (a rule without paths loads in every session)"
done

# 5. Subagents: name, description, tools and model are required; the model is an alias (haiku|sonnet|opus|inherit),
#    never a pinned ID that goes stale. An agent that can write (Edit/Write/MultiEdit/NotebookEdit or '*') or judges
#    work uses opus: `inherit` would hand a small-model session a small-model implementer. inherit = read-only only.
#    Every agent tells the caller how it stops: `BLOCKED: <question>`.
for a in .claude/agents/*.md; do
  [[ -e "$a" ]] || continue
  f="$(fm "$a")"
  for k in name description tools model; do
    grep -Eq "^$k:[[:space:]]*[^[:space:]]" <<<"$f" || fail "$a has no '$k:' frontmatter"
  done
  model="$(sed -n 's/^model:[[:space:]]*//p' <<<"$f" | tr -d '[:space:]')"
  tools="$(sed -n 's/^tools:[[:space:]]*//p' <<<"$f")"
  tools="${tools//[\"\']/}" # tools: "*" is YAML for the bare '*'
  aname="$(sed -n 's/^name:[[:space:]]*//p' <<<"$f" | tr -d '[:space:]')"
  case "$model" in
    haiku | sonnet | opus | fable | inherit | "") ;;
    *) fail "$a: model '$model' is not an alias (haiku|sonnet|opus|fable|inherit); pinned model IDs go stale" ;;
  esac
  writes=0
  # '*' alone means every tool; a wildcard inside an MCP name (mcp__context7__*) does not.
  grep -Eq '(^|[^A-Za-z_])(Edit|Write|MultiEdit|NotebookEdit)([^A-Za-z_]|$)|(^|,)[[:space:]]*\*[[:space:]]*(,|$)' <<<"$tools" && writes=1
  if (( writes )) && [[ "$model" != opus ]]; then
    fail "$a can write ($tools) but has 'model: $model': agents that write use opus (inherit is for read-only agents)"
  elif [[ "$aname" =~ $JUDGE_RE ]] && [[ "$model" != opus ]]; then
    fail "$a judges work but has 'model: $model': review/QA agents use opus"
  fi
  grep -q 'BLOCKED:' "$a" || fail "$a does not state the output contract ('BLOCKED: <question>' when it needs a decision)"
  grep -Eq '^maxTurns:[[:space:]]*[1-9][0-9]*[[:space:]]*$' <<<"$f" || fail "$a has no 'maxTurns: <n>' (a runaway subagent burns turns and tokens)"
  disallowed="$(sed -n 's/^disallowedTools:[[:space:]]*//p' <<<"$f")"
  # MCP servers this agent adds (mcpServers entries, by name or inline) and the MCP tools it lists.
  agent_mcp="$(sed -n '/^mcpServers:/,/^[A-Za-z]/p' <<<"$f" | sed -nE 's/^[[:space:]]*-[[:space:]]+([A-Za-z0-9_.-]+):?[[:space:]]*$/\1/p')"
  tool_mcp="$(grep -Eo 'mcp__[A-Za-z0-9_.-]+' <<<"$tools" | sed -E 's/^mcp__//; s/__.*$//' | sort -u)"
  shared_mcp="$(jq -r '.mcpServers // {} | keys[]' .mcp.json 2>/dev/null || true)"
  for m in $agent_mcp; do
    [[ -z "$tools" ]] || grep -q "mcp__${m}__" <<<"$tools" \
      || fail "$a adds MCP server '$m' but its tools list has no mcp__${m}__* (with an explicit tools list, unlisted MCP tools are unusable)"
  done
  for m in $tool_mcp; do
    printf '%s\n%s\n' "$agent_mcp" "$shared_mcp" | grep -qx -- "$m" || fail "$a lists mcp__${m}__ tools but no server '$m' (not in its mcpServers, not in .mcp.json)"
  done
  if (( writes )); then
    grep -Eq '(^|[^A-Za-z])(WebFetch|WebSearch)([^A-Za-z]|$)' <<<"$tools" \
      && fail "$a can write and has web tools ($tools): lethal trifecta. Give web access to a read-only agent instead"
    for m in $(printf '%s\n%s\n' "$agent_mcp" "$tool_mcp" | sort -u); do
      [[ " $TRUSTED_WRITER_MCP " == *" $m "* ]] \
        || fail "$a can write and uses MCP server '$m' (outside content): lethal trifecta. Move it to a read-only agent or add it to TRUSTED_WRITER_MCP with a reason"
    done
  fi
  if [[ "$aname" =~ reviewer ]]; then
    for t in Edit Write; do
      grep -Eq "(^|[^A-Za-z])$t([^A-Za-z]|\$)" <<<"$disallowed" || fail "$a is a reviewer but does not have '$t' in disallowedTools (reviewers report, they don't fix)"
    done
  fi
  while IFS= read -r sk; do
    [[ -z "$sk" ]] && continue
    sf=".claude/skills/$sk/SKILL.md"
    [[ -f "$sf" ]] || continue # a plugin skill (plugin:name): its size is not ours to measure
    n="$(wc -c <"$sf" | tr -d ' ')"
    (( n <= MAX_PRELOAD_BYTES )) || fail "$a preloads skill '$sk' ($n bytes, max $MAX_PRELOAD_BYTES): skills: injects the full text; let the agent invoke it instead"
  done < <(sed -n '/^skills:/,/^[A-Za-z]/p' <<<"$f" | sed -nE 's/^[[:space:]]*-[[:space:]]+([^[:space:]#]+).*$/\1/p')
done
if [[ ! -f "$REVIEWER" ]]; then
  fail "$REVIEWER is missing (branch review before the PR)"
else
  grep -q 'docs/review-checklist\.md' "$REVIEWER" || fail "$REVIEWER does not point at docs/review-checklist.md"
fi
[[ -f docs/review-checklist.md ]] || fail "docs/review-checklist.md is missing (the one review checklist for agents and humans)"
for sk in .claude/skills/*/SKILL.md; do
  [[ -e "$sk" ]] || continue
  for k in name description; do fm "$sk" | grep -q "^$k:" || fail "$sk has no '$k:' frontmatter"; done
done

# 6. Lessons: the always-loaded rule list (one line per rule, each saying what enforces it) and the archive with the
#    stories (not auto-loaded). In both, the Format line comes before the first entry and entries start with a date.
L="$LESSON_RULES"; A="$LESSON_ARCHIVE"
if [[ ! -f "$L" ]]; then
  fail "$L is missing (the short, always-loaded list of rules learned)"
else
  fmt_line="$(grep -n '^Format:' "$L" | head -n 1 | cut -d: -f1)"
  first="$(grep -n '^- ' "$L" | head -n 1 | cut -d: -f1)"
  if [[ -z "$fmt_line" ]]; then fail "$L has no 'Format:' line"
  elif [[ -n "$first" ]] && (( first < fmt_line )); then fail "$L: an entry (line $first) sits above the 'Format:' line; new entries go right below it"
  fi
  odd="$(grep -n '^- ' "$L" | grep -Ev '^[0-9]+:- [0-9]{4}-[0-9]{2}-[0-9]{2} · .* · automated: (hook|selftest|test|ci|no)([[:space:],(]|$)' || true)"
  [[ -z "$odd" ]] || fail "$L: every rule is '- YYYY-MM-DD · <rule> · automated: hook|selftest|test|ci|no': $(head -n 1 <<<"$odd" | cut -c1-90)"
  has_paths "$L" && fail "$L has 'paths:' frontmatter, so it no longer loads in every session"
fi
if [[ ! -f "$A" ]]; then
  fail "$A is missing (the lessons archive: the full story of each mistake)"
else
  grep -q '^Format:' "$A" || fail "$A has no 'Format:' line"
  log="$(sed -n '/^## Log/,/^## /p' "$A")"
  odd="$(grep '^- ' <<<"$log" | grep -Ev '^- [0-9]{4}-[0-9]{2}-[0-9]{2} · ' || true)"
  [[ -z "$odd" ]] || fail "$A: entries in '## Log' must start with '- YYYY-MM-DD · ': $(head -n 1 <<<"$odd" | cut -c1-80)"
  { grep -Eq "^@${A//./\\.}[[:space:]]*$" CLAUDE.md AGENTS.md 2>/dev/null || [[ "$A" == .claude/rules/* ]]; } \
    && fail "$A is loaded in every session; keep the archive out of context (only $L is always loaded)"
fi

# 7. CI: the same definition of done as local (parity), least privilege, a timeout on every job, a UI evidence check.
if [[ ! -f "$ci" ]]; then
  fail "$ci is missing (local hooks can be switched off; CI can't)"
else
  # Commands, not text: a step label, a comment or `true # scripts/x.sh` names a script without running it.
  ci_cmds="$(commands_of "$ci")"
  runs_cmd "scripts/verify.sh" "$ci_cmds" || fail "$ci does not run scripts/verify.sh (CI must check what local 'done' checks)"
  for need in $HARNESS_RUNS; do
    runs_cmd "$need" "$ci_cmds" || fail "$ci no longer runs $need"
  done
  on_block="$(sed -n '/^on:/,/^[a-z]/p' "$ci")"
  grep -Eq '^[[:space:]]+paths(-ignore)?:' <<<"$on_block" \
    && fail "$ci: a workflow-level paths filter under 'on:' would skip required checks; filter inside a job instead"
  # A skipped or failing-but-ignored job or step still lets the check pass: no job-level if:, no if: that is always
  # false, no continue-on-error, and a step that runs a harness check has no if:.
  ci_jobs="$(sed -n '/^jobs:/,$p' "$ci")"
  grep -Eq '^    if:' <<<"$ci_jobs" && fail "$ci: a job-level 'if:' can skip a required job (a skipped job counts as passed)"
  grep -Eq '^[[:space:]]+if:[[:space:]]*(\$\{\{[[:space:]]*)?["'\'']?(false|0)["'\'']?[[:space:]]*(\}\})?[[:space:]]*$' <<<"$ci_jobs" \
    && fail "$ci: an 'if:' that is always false skips a step or job"
  grep -Eq '^[[:space:]]+continue-on-error:' <<<"$ci_jobs" && fail "$ci: 'continue-on-error' lets a required job pass while a step fails"
  step=""
  check_step() {
    [[ -z "$step" ]] && return 0
    local c n
    c="$(commands_of /dev/stdin <<<"$step")"
    for n in $HARNESS_RUNS; do
      if runs_cmd "$n" "$c" && grep -Eq '^        if:' <<<"$step"; then fail "$ci: the step that runs $n has an 'if:' (harness checks run on every PR)"; return 0; fi
    done
  }
  while IFS= read -r line; do
    if [[ "$line" =~ ^\ \ \ \ \ \ -\  || "$line" =~ ^\ \ [A-Za-z0-9_-]+: ]]; then check_step; step=""; fi
    step+="$line"$'\n'
  done <<<"$ci_jobs"
  check_step
fi
if [[ -f scripts/verify.sh ]]; then
  # Command lines, plus the entries of a list it loops over (harness_checks=(...) / harness_checks+=(...)).
  verify_cmds="$(commands_of scripts/verify.sh; sed -nE 's/^.*harness_checks\+?=\(([^)]*)\).*$/\1/p' scripts/verify.sh | tr ' ' '\n')"
  for need in $HARNESS_RUNS; do
    runs_cmd "$need" "$verify_cmds" || fail "scripts/verify.sh no longer runs $need (local done must match CI)"
  done
fi
for wf in .github/workflows/*.yml; do
  [[ -e "$wf" ]] || continue
  body="$(sed -n '/^jobs:/,$p' "$wf")"
  jobs="$(grep -cE '^  [A-Za-z0-9_-]+:[[:space:]]*$' <<<"$body")"
  timeouts="$(grep -cE '^    timeout-minutes:' <<<"$body")"
  perms="$(grep -cE '^    permissions:' <<<"$body")"
  [[ "$jobs" == "$timeouts" ]] || fail "$wf: $jobs jobs but $timeouts timeout-minutes (every job needs one; a hung job burns minutes)"
  [[ "$jobs" == "$perms" ]] || fail "$wf: $jobs jobs but $perms job-level permissions blocks (grant per job, least privilege)"
  top="$(sed -n '/^permissions:/,/^[a-z]/p' "$wf")"
  grep -q 'write' <<<"$top" && fail "$wf: workflow-level permissions must be read-only; grant write per job"
done
if [[ ! -f "$uie" ]]; then
  fail "$uie is missing (PRs that change UI must show a screenshot)"
else
  grep -q 'scripts/check-ui-evidence.sh' "$uie" || fail "$uie no longer runs scripts/check-ui-evidence.sh"
  grep -q 'edited' "$uie" || fail "$uie must re-run when the PR body is edited (pull_request types: edited)"
fi

# 8. Context diet: what loads in every session stays small, and so does every rule file. Detail goes in a
#    path-scoped rule, a skill or docs/ (read on demand).
always=()
[[ -f CLAUDE.md ]] && always+=(CLAUDE.md)
if [[ -f CLAUDE.md ]]; then
  while IFS= read -r imp; do [[ -f "$imp" ]] && always+=("$imp"); done < <(sed -n 's/^@\([^[:space:]]*\)[[:space:]]*$/\1/p' CLAUDE.md)
fi
for r in .claude/rules/*.md; do
  [[ -e "$r" ]] || continue
  has_paths "$r" || always+=("$r")
done
total=0; parts=""
for f in "${always[@]+"${always[@]}"}"; do
  n="$(wc -c <"$f" | tr -d ' ')"; total=$((total + n)); parts+="${parts:+, }$f $n"
done
echo "check-harness: always-loaded context $total bytes (max $MAX_ALWAYS_BYTES): $parts"
(( total <= MAX_ALWAYS_BYTES )) \
  || fail "always-loaded context is $total bytes (max $MAX_ALWAYS_BYTES): move detail out of CLAUDE.md/AGENTS.md/always-loaded rules into docs/ or a path-scoped rule"
for r in .claude/rules/*.md; do
  [[ -e "$r" ]] || continue
  n="$(wc -c <"$r" | tr -d ' ')"
  (( n <= MAX_RULE_BYTES )) || fail "$r is $n bytes (max $MAX_RULE_BYTES per rule): move reference detail to docs/"
done

# 9. Branch protection requires the names in .github/required-checks.txt: each must be the name of exactly one job in
#    ci.yml (its name:, or its id when it has no name:), or renaming a job silently blocks every PR.
rc=.github/required-checks.txt
if [[ ! -f "$rc" ]]; then
  fail "$rc is missing (the check names branch protection requires)"
elif [[ -f "$ci" ]]; then
  n_req=0
  while IFS= read -r chk || [[ -n "$chk" ]]; do
    [[ -z "${chk// /}" || "$chk" == \#* ]] && continue
    n_req=$((n_req + 1))
    hits="$(job_names "$ci" | grep -cxF -- "$chk" || true)"
    [[ "$hits" == 1 ]] || fail "$ci: required check '$chk' is the name of $hits jobs (need exactly 1). Renaming a job? Update branch protection and $rc in the same change."
  done <"$rc"
  (( n_req > 0 )) || fail "$rc lists no checks"
fi

if (( bad )); then echo "check-harness: FAIL"; exit 1; fi
echo "check-harness: PASS"
