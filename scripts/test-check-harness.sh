#!/usr/bin/env bash
# scripts/test-check-harness.sh — mutation test for scripts/check-harness.sh: copy the harness into a throwaway
# folder, break one rule at a time and check that check-harness.sh fails with the expected message (and that the
# unbroken copy passes). A rule without a case here could be deleted or weakened without anyone noticing.
# Run by scripts/verify.sh (full run) and the CI job "harness". Usage: scripts/test-check-harness.sh
# The files each mutation breaks are found by role, like check-harness.sh does: .claude/harness.json "names" maps a role
# to this repo's file (an adopted harness keeps its own names), else the template name. No edits needed after adopt.
set -uo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
command -v jq >/dev/null || { echo "test-check-harness: jq is required" >&2; exit 1; }

# Role files (see check-harness.sh): the mutations below use these, exported so perl reads them as $ENV{...}.
role() { local v; v="$(jq -r --arg k "$1" '.names[$k] // empty' "$root/.claude/harness.json" 2>/dev/null)"; echo "${v:-$2}"; }
export BG EG WR RV PL RO JG PR UI REQ1
BG="$(role bash_guard block-dangerous.sh)"; EG="$(role edit_guard protect-files.sh)"
WR="$(role writer implementer.md)"; RV="$(role reviewer reviewer.md)"; PL="$(role planner planner.md)"
RO="$(role readonly scout.md)"; JG="$(role judge qa-evidence.md)"; PR="$(role path_rule tests.md)"
UI="$(role ui_evidence ui-evidence.yml)"
# The first required check (a job name, or a job id).
REQ1="$(grep -v '^#' "$root/.github/required-checks.txt" 2>/dev/null | grep -m 1 '[^[:space:]]' || true)"

# Everything check-harness.sh reads.
FILES=(CLAUDE.md AGENTS.md .mcp.json .claude/settings.json .claude/harness.json .claude/agents .claude/hooks .claude/rules
  .claude/skills .github scripts docs)
# A .gitignore like the one a real repo has (a template library may have none of its own).
GITIGNORE='.env
.env.*
!.env.example
!.env.sample
!.env.template
secrets/
*.pem
*.key
id_rsa
'

fresh_copy() {
  local d="$work/repo" f
  rm -rf "$d"; mkdir -p "$d"
  for f in "${FILES[@]}"; do
    [[ -e "$root/$f" ]] || continue
    mkdir -p "$d/$(dirname "$f")"
    cp -Rp "$root/$f" "$d/$f"
  done
  printf '%s' "$GITIGNORE" >"$d/.gitignore"
  echo "$d"
}

# In-place edit that works with BSD and GNU tools.
edit() { perl -0pi -e "$1" "$2"; }
# Content and the executable bit of every file: a mutation that only runs chmod is a change too.
snapshot() { { find . -type f -exec cksum {} +; find . -type f -perm -100 -print | sed 's/^/x /'; } | sort | cksum; }

pass=0; fail=0
# check <want-exit> <expected message regex or -> <label> <mutation (bash, runs inside the copy)>
check() {
  local want="$1" expect="$2" label="$3" mutation="$4" d out got matched=1
  d="$(fresh_copy)"
  local before after
  before="$(cd "$d" && snapshot)"
  (cd "$d" && eval "$mutation") || { fail=$((fail + 1)); echo "  FAIL  mutation did not apply: $label"; return; }
  # A mutation that changes nothing (a file or line renamed since) would "pass" without testing anything.
  after="$(cd "$d" && snapshot)"
  if [[ "$mutation" != true && "$before" == "$after" ]]; then
    fail=$((fail + 1)); echo "  FAIL  mutation changed nothing (stale file or pattern): $label"; return
  fi
  out="$(cd "$d" && bash scripts/check-harness.sh 2>&1)"; got=$?
  if [[ "$expect" != - ]]; then grep -Eq -- "$expect" <<<"$out" || matched=0; fi
  if [[ "$got" == "$want" ]] && (( matched )); then
    pass=$((pass + 1)); printf '  ok    exit=%s  %s\n' "$got" "$label"
  else
    fail=$((fail + 1)); printf '  FAIL  exit=%s want=%s  %s (expected /%s/)\n' "$got" "$want" "$label" "$expect"
    grep -v '^check-harness: always-loaded' <<<"$out" | head -n 6 | sed 's/^/        │ /'
  fi
}
A=.claude/agents
# add_mcp <agent file> <server>: list the server's tools and add it to mcpServers (creating the block if needed).
add_mcp() {
  edit "s/^(tools:[^\\n]*)\$/\$1, mcp__$2__*/m" "$1"
  if grep -q '^mcpServers:' "$1"; then edit "s/^(mcpServers:\\n)/\$1  - $2\\n/m" "$1"; else edit "s/^(maxTurns:)/mcpServers:\\n  - $2\\n\$1/m" "$1"; fi
}

check 0 'check-harness: PASS' "unchanged harness passes" 'true'
# The mutation checksum sees the executable bit: a chmod-only mutation is not "changed nothing".
# shellcheck disable=SC2016 # expanded when the mutation runs
check 1 "$EG is not executable" "hook loses its executable bit (chmod only)" 'chmod -x ".claude/hooks/$EG"'
# §1 context files
check 1 'does not import AGENTS.md' "CLAUDE.md without @AGENTS.md" "edit 's/^\\@AGENTS\\.md\\s*\$//m' CLAUDE.md"
# §2 settings: guard wiring, secrets denied, templates readable
check 1 "does not wire .claude/hooks/$BG" "bash guard not wired" \
  "jq 'del(.hooks.PreToolUse[] | select(.matcher == \"Bash\"))' .claude/settings.json > s && mv s .claude/settings.json"
check 1 'no longer denies Read\(\./\.env\)' "deny loses Read(./.env)" \
  "jq '.permissions.deny -= [\"Read(./.env)\"]' .claude/settings.json > s && mv s .claude/settings.json"
check 1 'also blocks the committed template .env.example' "deny Read(./.env.*) hides .env.example" \
  "jq '.permissions.deny += [\"Read(./.env.*)\"]' .claude/settings.json > s && mv s .claude/settings.json"
# §2b .gitignore
check 1 'does not ignore certs/server.pem' ".gitignore loses *.pem" "edit 's/^\\*\\.pem\\n//m' .gitignore"
check 1 'ignores the committed template .env.example' ".gitignore ignores .env.example" "edit 's/^!\\.env\\.example\\n//m' .gitignore"
# §3 hooks
check 1 "$EG has no case" "hook without a selftest case" "edit 's/^.*[|\\t]\\Q\$ENV{EG}\\E[|\\t].*\\n//mg' .claude/hooks/selftest.cases"
check 1 'reads JSON with jq but does not fail closed' "hook reads jq without require_jq (fails open)" \
  "edit 's/^require_jq [^\\n]*\\n//m' \".claude/hooks/\$EG\""
# §4 rule scoping
check 1 "$PR has no 'paths:' frontmatter" "rule without paths:" "edit 's/^paths:.*\\n//m' \".claude/rules/\$PR\""
# §5 agents: frontmatter, model rules, contract, maxTurns, trifecta, MCP consistency, reviewer read-only, preload size
check 1 "$WR can write .* 'model: inherit'" "write-capable agent with model: inherit" "edit 's/^model: opus/model: inherit/m' \"$A/\$WR\""
check 1 "$WR can write .* 'model: sonnet'" "write-capable agent on a weaker model" "edit 's/^model: opus/model: sonnet/m' \"$A/\$WR\""
check 1 "$RV judges work but has 'model: sonnet'" "judging agent on a weaker model" "edit 's/^model: opus/model: sonnet/m' \"$A/\$RV\""
check 1 "is not an alias" "pinned model ID" "edit 's/^model:[^\\n]*/model: claude-opus-4-0/m' \"$A/\$PL\""
check 0 'check-harness: PASS' "read-only agent with model: inherit is allowed" "edit 's/^model:[^\\n]*/model: inherit/m' \"$A/\$RO\""
check 1 "$RO has no 'model:'" "agent without model" "edit 's/^model:.*\\n//m' \"$A/\$RO\""
check 1 "tmp-writer.md can write .* 'model: inherit'" "new agent with tools: * and model: inherit" \
  "printf -- '---\\nname: tmp-writer\\ndescription: x\\ntools: \"*\"\\nmodel: inherit\\nmaxTurns: 5\\n---\\nBLOCKED: q\\n' > $A/tmp-writer.md"
check 1 "$RV has no 'tools:'" "agent without tools" "edit 's/^tools:.*\\n//m' \"$A/\$RV\""
check 1 'does not state the output contract' "agent without BLOCKED contract" "edit 's/BLOCKED:/STOPPED:/g' \"$A/\$RO\""
check 1 "$JG has no 'maxTurns" "agent without maxTurns" "edit 's/^maxTurns:.*\\n//m' \"$A/\$JG\""
check 1 'has web tools .*lethal trifecta' "writer with WebFetch" "edit 's/^(tools:[^\\n]*)\$/\$1, WebFetch/m' \"$A/\$WR\""
check 1 "uses MCP server 'slack' .*lethal trifecta" "writer with an untrusted MCP server" "add_mcp \"$A/\$WR\" slack"
check 0 'check-harness: PASS' "read-only agent may use any MCP server" "add_mcp \"$A/\$PL\" slack"
check 1 "adds MCP server 'zz-docs' but its tools list has no mcp__zz-docs__" "mcpServers without its tools" \
  "add_mcp \"$A/\$PL\" zz-docs && edit 's/, mcp__zz-docs__\\*//' \"$A/\$PL\""
check 1 "lists mcp__nosuch__ tools but no server 'nosuch'" "MCP tools without a server" "edit 's/^(tools:[^\\n]*)\$/\$1, mcp__nosuch__*/m' \"$A/\$RV\""
check 1 "is a reviewer but does not have 'Edit' in disallowedTools" "reviewer may edit" "edit 's/^disallowedTools:.*\\n//m' \"$A/\$RV\""
check 1 "preloads skill 'big'" "preloaded skill over 6 KB" \
  "mkdir -p .claude/skills/big && { printf -- '---\\nname: big\\ndescription: x\\n---\\n'; perl -e 'print \"x\" x 7000'; } > .claude/skills/big/SKILL.md && edit 's/^(maxTurns:)/skills:\\n  - big\\n\$1/m' \"$A/\$RO\""
check 1 "$RV does not point at docs/review-checklist.md" "reviewer without the checklist" "edit 's#docs/review-checklist\\.md#the checklist#g' \"$A/\$RV\""
check 1 'docs/review-checklist.md is missing' "checklist file missing" "rm docs/review-checklist.md"
# §6 lessons
check 1 "sits above the 'Format:' line" "lessons rule above Format:" \
  "edit 's/^(Format:)/- 2026-12-04 · x · automated: no\\n\$1/m' .claude/rules/lessons-learned.md"
check 1 'every rule is .* automated' "lessons rule without automated:" "edit 's/^(- \\d{4}-[^\\n]*?) · automated: [^\\n]*/\$1/m' .claude/rules/lessons-learned.md"
check 1 "lessons-learned.md has 'paths:' frontmatter" "lessons rule list no longer always loaded" \
  "printf -- '---\\npaths: [\"docs/**\"]\\n---\\n' | cat - .claude/rules/lessons-learned.md > l && mv l .claude/rules/lessons-learned.md"
check 1 "entries in '## Log' must start with" "undated archive entry" "edit 's/(## Log[\\s\\S]*?^- )\\d{4}-\\d{2}-\\d{2} · /\$1Dec 1 · /m' docs/lessons.md"
check 1 'docs/lessons.md is loaded in every session' "archive imported into CLAUDE.md" "echo '@docs/lessons.md' >> CLAUDE.md"
# §7 CI parity (whole command lines), least privilege, timeouts, no skipped/ignored jobs or steps, ui evidence
check 1 'does not run scripts/verify.sh' "CI stops running verify.sh" "edit 's#run: (\\./)?scripts/verify\\.sh#run: pytest -q#g' .github/workflows/ci.yml"
check 1 'ci.yml no longer runs .claude/hooks/selftest.sh' "CI drops the hook self-test" "edit 's#^.*\\.claude/hooks/selftest\\.sh.*\\n##mg' .github/workflows/ci.yml"
check 1 'ci.yml no longer runs .claude/hooks/selftest.sh' "CI run turned into 'true # .claude/hooks/selftest.sh'" \
  "edit 's#^(\\s+(?:- )?(?:run: )?)(\\./)?\\.claude/hooks/selftest\\.sh\$#\$1true \\# .claude/hooks/selftest.sh#mg' .github/workflows/ci.yml"
check 1 'ci.yml no longer runs scripts/test-check-harness.sh' "CI step label names a script it no longer runs" \
  "edit 's#^(\\s+(?:- )?(?:run: )?)(\\./)?scripts/test-check-harness\\.sh\$#\$1echo scripts/test-check-harness.sh#mg' .github/workflows/ci.yml"
check 1 'verify.sh no longer runs scripts/check-harness.sh' "local done drops the harness check (no parity)" \
  "edit 's#(\\./)?scripts/check-harness\\.sh##g' scripts/verify.sh"
check 1 "a job-level 'if:' can skip a required job" "job-level if:" \
  "edit 's/(^jobs:[ \\t]*\\n(?:\\s*#[^\\n]*\\n)*  [A-Za-z0-9_-]+:[ \\t]*\\n)/\$1    if: github.event_name == \\x27push\\x27\\n/m' .github/workflows/ci.yml"
check 1 "an 'if:' that is always false" "step with if: false" "edit 's/^(      - name: [^\\n]*\\n)/\$1        if: \\\${{ false }}\\n/m' .github/workflows/ci.yml"
check 1 "the step that runs .claude/hooks/selftest.sh has an 'if:'" "harness step behind an if:" \
  "edit 's/^(      - name: [^\\n]*\\n)((?:        [^\\n]*\\n)*?        [^\\n]*\\.claude\\/hooks\\/selftest\\.sh)/\$1        if: github.event_name == \\x27push\\x27\\n\$2/m' .github/workflows/ci.yml"
check 1 "'continue-on-error' lets a required job pass" "step with continue-on-error" \
  "edit 's/^(      - name: [^\\n]*\\n)/\$1        continue-on-error: true\\n/m' .github/workflows/ci.yml"
check 1 'timeout-minutes' "job without timeout" "edit 's/^    timeout-minutes:[^\\n]*\\n//m' .github/workflows/ci.yml"
check 1 'job-level permissions' "job without its own permissions" "edit 's/^    permissions:\\n(      [^\\n]*\\n)*//m' \".github/workflows/\$UI\""
check 1 'workflow-level permissions must be read-only' "write at workflow level" "edit 's/^permissions:\\n  contents: read/permissions:\\n  contents: write/m' .github/workflows/ci.yml"
check 1 'workflow-level paths filter' "paths filter on ci.yml" "edit 's/^(  pull_request:[^\\n]*\\n)/\$1    paths: [\"src\\/**\"]\\n/m' .github/workflows/ci.yml"
check 1 "$UI is missing" "ui-evidence workflow removed" "rm \".github/workflows/\$UI\""
check 1 'must re-run when the PR body is edited' "ui-evidence ignores body edits" "edit 's/,\\s*edited|edited,\\s*//' \".github/workflows/\$UI\""
# §8 context bytes
check 1 'always-loaded context is [0-9]+ bytes \(max 20480\)' "always-loaded total over 20 KB" "perl -e 'print \"x\" x 3000, \"\\n\" for 1..7' >> AGENTS.md"
check 1 'always-loaded context is [0-9]+ bytes' "a new rule without paths: counts" \
  "perl -e 'print \"y\" x 5000, \"\\n\" for 1..1' > .claude/rules/new.md; perl -e 'print \"z\" x 3000, \"\\n\" for 1..5' >> AGENTS.md"
check 1 "$PR is [0-9]+ bytes \\(max 6144" "rule over 6 KB" "perl -e 'print \"x\" x 4000, \"\\n\" for 1..2' >> \".claude/rules/\$PR\""
# §9 required checks: a job's name:, or its id when it has no name:
check 1 "required check '.*' is the name of 0 jobs" "renamed required job" \
  "edit 's/^(    name: )[\"\\x27]?\\Q\$ENV{REQ1}\\E[\"\\x27]?\$/\${1}Renamed job/m or s/^  \\Q\$ENV{REQ1}\\E:\$/  renamed-job:/m' .github/workflows/ci.yml"
check 1 'is the name of 2 jobs' "two jobs with a required name" \
  "printf '  dup-job:\\n    name: %s\\n    runs-on: ubuntu-latest\\n    timeout-minutes: 5\\n    permissions:\\n      contents: read\\n    steps:\\n      - run: echo x\\n' \"\$REQ1\" >> .github/workflows/ci.yml"
check 0 'check-harness: PASS' "a job without name: is matched by its id" \
  "printf '  id-only-job:\\n    runs-on: ubuntu-latest\\n    timeout-minutes: 5\\n    permissions:\\n      contents: read\\n    steps:\\n      - run: echo x\\n' >> .github/workflows/ci.yml && echo id-only-job >> .github/required-checks.txt"
check 1 "required check 'named-job' is the name of 0 jobs" "a job with a name: is not matched by its id" \
  "printf '  named-job:\\n    name: Something else\\n    runs-on: ubuntu-latest\\n    timeout-minutes: 5\\n    permissions:\\n      contents: read\\n    steps:\\n      - run: echo x\\n' >> .github/workflows/ci.yml && echo named-job >> .github/required-checks.txt"
check 1 'required-checks.txt is missing' "required-checks.txt removed" "rm .github/required-checks.txt"
# Adopt mode: role names come from .claude/harness.json, so a renamed reviewer is checked under its own name.
check 0 'check-harness: PASS' "adopted names: reviewer renamed, mapped in harness.json" \
  "mv \"$A/\$RV\" $A/renamed-reviewer.md && edit 's/^name: [^\\n]*/name: renamed-reviewer/m' $A/renamed-reviewer.md && { jq '.names.reviewer = \"renamed-reviewer.md\"' .claude/harness.json 2>/dev/null || echo '{\"names\":{\"reviewer\":\"renamed-reviewer.md\"}}'; } > h && mv h .claude/harness.json"
check 1 'renamed-reviewer.md does not point at docs/review-checklist.md' "adopted names: the mapped reviewer is the one checked" \
  "mv \"$A/\$RV\" $A/renamed-reviewer.md && edit 's/^name: [^\\n]*/name: renamed-reviewer/m; s#docs/review-checklist\\.md#the checklist#g' $A/renamed-reviewer.md && { jq '.names.reviewer = \"renamed-reviewer.md\"' .claude/harness.json 2>/dev/null || echo '{\"names\":{\"reviewer\":\"renamed-reviewer.md\"}}'; } > h && mv h .claude/harness.json"

echo "test-check-harness: $pass passed, $fail failed"
(( fail == 0 ))
