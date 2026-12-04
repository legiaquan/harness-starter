#!/usr/bin/env bash
# scripts/test-check-harness.sh — mutation test for scripts/check-harness.sh: copy the harness into a throwaway
# folder, break one rule at a time and check that check-harness.sh fails with the expected message (and that the
# unbroken copy passes). A rule without a case here could be deleted or weakened without anyone noticing.
# Run by scripts/verify.sh (full run) and the CI job "harness". Usage: scripts/test-check-harness.sh
set -uo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

# Everything check-harness.sh reads.
FILES=(CLAUDE.md AGENTS.md .mcp.json .claude/settings.json .claude/agents .claude/hooks .claude/rules .claude/skills
  .github scripts docs)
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

pass=0; fail=0
# check <want-exit> <expected message regex or -> <label> <mutation (bash, runs inside the copy)>
check() {
  local want="$1" expect="$2" label="$3" mutation="$4" d out got matched=1
  d="$(fresh_copy)"
  local before after
  before="$(cd "$d" && find . -type f -exec cksum {} + | sort | cksum)"
  (cd "$d" && eval "$mutation") || { fail=$((fail + 1)); echo "  FAIL  mutation did not apply: $label"; return; }
  # A mutation that changes nothing (a file or line renamed since) would "pass" without testing anything.
  after="$(cd "$d" && find . -type f -exec cksum {} + | sort | cksum)"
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

check 0 'check-harness: PASS' "unchanged harness passes" 'true'
# §1 context files
check 1 'does not import AGENTS.md' "CLAUDE.md without @AGENTS.md" "edit 's/^\\@AGENTS\\.md\\s*\$//m' CLAUDE.md"
# §2 settings: guard wiring, secrets denied, templates readable
check 1 'does not wire .claude/hooks/block-dangerous.sh' "bash guard not wired" \
  "jq 'del(.hooks.PreToolUse[] | select(.matcher == \"Bash\"))' .claude/settings.json > s && mv s .claude/settings.json"
check 1 'no longer denies Read\(\./\.env\)' "deny loses Read(./.env)" "edit 's#\"Read\\(\\./\\.env\\)\",##' .claude/settings.json"
check 1 'also blocks the committed template .env.example' "deny Read(./.env.*) hides .env.example" \
  "edit 's#\"Read\\(\\./\\.env\\)\",#\"Read(./.env)\", \"Read(./.env.*)\",#' .claude/settings.json"
# §2b .gitignore
check 1 'does not ignore certs/server.pem' ".gitignore loses *.pem" "edit 's/^\\*\\.pem\\n//m' .gitignore"
check 1 'ignores the committed template .env.example' ".gitignore ignores .env.example" "edit 's/^!\\.env\\.example\\n//m' .gitignore"
# §3 hooks
check 1 'protect-files.sh has no case' "hook without a selftest case" "edit 's/^.*[|\\t]protect-files\\.sh[|\\t].*\\n//mg' .claude/hooks/selftest.cases"
check 1 'reads JSON with jq but does not fail closed' "hook reads jq without require_jq (fails open)" \
  "edit 's/^require_jq protect-files\\.sh\\n//m' .claude/hooks/protect-files.sh"
# §4 rule scoping
check 1 "tests.md has no 'paths:' frontmatter" "rule without paths:" "edit 's/^paths:.*\\n//m' .claude/rules/tests.md"
# §5 agents: frontmatter, model rules, contract, maxTurns, trifecta, MCP consistency, reviewer read-only, preload size
check 1 "implementer.md can write .* 'model: inherit'" "write-capable agent with model: inherit" \
  "edit 's/^model: opus/model: inherit/m' .claude/agents/implementer.md"
check 1 "implementer.md can write .* 'model: sonnet'" "write-capable agent on a weaker model" \
  "edit 's/^model: opus/model: sonnet/m' .claude/agents/implementer.md"
check 1 "reviewer.md judges work but has 'model: sonnet'" "judging agent on a weaker model" "edit 's/^model: opus/model: sonnet/m' .claude/agents/reviewer.md"
check 1 "is not an alias" "pinned model ID" "edit 's/^model: opus/model: claude-opus-4-0/m' .claude/agents/planner.md"
check 0 'check-harness: PASS' "read-only agent with model: inherit is allowed" "edit 's/^model: haiku/model: inherit/m' .claude/agents/scout.md"
check 1 "scout.md has no 'model:'" "agent without model" "edit 's/^model:.*\\n//m' .claude/agents/scout.md"
check 1 "tmp-writer.md can write .* 'model: inherit'" "new agent with tools: * and model: inherit" \
  "printf -- '---\\nname: tmp-writer\\ndescription: x\\ntools: \"*\"\\nmodel: inherit\\nmaxTurns: 5\\n---\\nBLOCKED: q\\n' > .claude/agents/tmp-writer.md"
check 1 "reviewer.md has no 'tools:'" "agent without tools" "edit 's/^tools:.*\\n//m' .claude/agents/reviewer.md"
check 1 'does not state the output contract' "agent without BLOCKED contract" "edit 's/BLOCKED:/STOPPED:/g' .claude/agents/scout.md"
check 1 "qa-evidence.md has no 'maxTurns" "agent without maxTurns" "edit 's/^maxTurns:.*\\n//m' .claude/agents/qa-evidence.md"
check 1 'has web tools .*lethal trifecta' "writer with WebFetch" "edit 's/^(tools: Read, Grep, Glob, Edit, Write, Bash)/\$1, WebFetch/m' .claude/agents/implementer.md"
check 1 "uses MCP server 'slack' .*lethal trifecta" "writer with an untrusted MCP server" \
  "edit 's/^(tools: Read, Grep, Glob, Edit, Write, Bash, mcp__context7__\\*)/\$1, mcp__slack__*/m; s/^(mcpServers:\\n)/\$1  - slack\\n/m' .claude/agents/implementer.md"
check 0 'check-harness: PASS' "read-only agent may use any MCP server" \
  "edit 's/^(tools: Read, Grep, Glob, Bash, mcp__context7__\\*)/\$1, mcp__slack__*/m; s/^(mcpServers:\\n)/\$1  - slack\\n/m' .claude/agents/planner.md"
check 1 "adds MCP server 'context7' but its tools list has no mcp__context7__" "mcpServers without its tools" \
  "edit 's/, mcp__context7__\\*//' .claude/agents/planner.md"
check 1 "lists mcp__github__ tools but no server 'github'" "MCP tools without a server" \
  "edit 's/^(tools: Read, Grep, Glob, Bash)\$/\$1, mcp__github__*/m' .claude/agents/reviewer.md"
check 1 "is a reviewer but does not have 'Edit' in disallowedTools" "reviewer may edit" "edit 's/^disallowedTools: Edit, Write, mcp__\\*/disallowedTools: mcp__*/m' .claude/agents/reviewer.md"
check 1 "preloads skill 'big'" "preloaded skill over 6 KB" \
  "mkdir -p .claude/skills/big && { printf -- '---\\nname: big\\ndescription: x\\n---\\n'; perl -e 'print \"x\" x 7000'; } > .claude/skills/big/SKILL.md && edit 's/^(maxTurns: 15)/skills:\\n  - big\\n\$1/m' .claude/agents/scout.md"
check 1 'reviewer.md does not point at docs/review-checklist.md' "reviewer without the checklist" "edit 's#docs/review-checklist\\.md#the checklist#g' .claude/agents/reviewer.md"
check 1 'docs/review-checklist.md is missing' "checklist file missing" "rm docs/review-checklist.md"
# §6 lessons
check 1 "sits above the 'Format:' line" "lessons rule above Format:" \
  "edit 's/^(Format:)/- 2026-12-04 · x · automated: no\\n\$1/m' .claude/rules/lessons-learned.md"
check 1 'every rule is .* automated' "lessons rule without automated:" "edit 's/ · automated: hook \\(stop-gate\\.sh\\)//' .claude/rules/lessons-learned.md"
check 1 "lessons-learned.md has 'paths:' frontmatter" "lessons rule list no longer always loaded" \
  "printf -- '---\\npaths: [\"docs/**\"]\\n---\\n' | cat - .claude/rules/lessons-learned.md > l && mv l .claude/rules/lessons-learned.md"
check 1 "entries in '## Log' must start with" "undated archive entry" "edit 's/^- 2026-12-01 · /- Dec 1 · /m' docs/lessons.md"
check 1 'docs/lessons.md is loaded in every session' "archive imported into CLAUDE.md" "echo '@docs/lessons.md' >> CLAUDE.md"
# §7 CI parity, least privilege, timeouts, ui evidence
check 1 'does not run scripts/verify.sh' "CI stops running verify.sh" "edit 's#run: scripts/verify.sh#run: pytest -q#' .github/workflows/ci.yml"
check 1 'ci.yml no longer runs .claude/hooks/selftest.sh' "CI drops the hook self-test" "edit 's#^.*\\.claude/hooks/selftest\\.sh\\n##m' .github/workflows/ci.yml"
check 1 'verify.sh no longer runs check-harness.sh' "local done drops the harness check (no parity)" "edit 's#^.*check-harness\\.sh.*\\n##mg' scripts/verify.sh"
check 1 'timeout-minutes' "job without timeout" "edit 's/^    timeout-minutes: 20\\n//m' .github/workflows/ci.yml"
check 1 'job-level permissions' "job without its own permissions" "edit 's/^    permissions:\\n      contents: read\\n//m' .github/workflows/ui-evidence.yml"
check 1 'workflow-level permissions must be read-only' "write at workflow level" "edit 's/^permissions:\\n  contents: read/permissions:\\n  contents: write/m' .github/workflows/ci.yml"
check 1 'workflow-level paths filter' "paths filter on ci.yml" "edit 's/^(  pull_request:\\n)/\$1    paths: [\"bot\\/**\"]\\n/m' .github/workflows/ci.yml"
check 1 'ui-evidence.yml is missing' "ui-evidence workflow removed" "rm .github/workflows/ui-evidence.yml"
check 1 'must re-run when the PR body is edited' "ui-evidence ignores body edits" "edit 's/, edited//' .github/workflows/ui-evidence.yml"
# §8 context bytes
check 1 'always-loaded context is [0-9]+ bytes \(max 20480\)' "always-loaded total over 20 KB" "perl -e 'print \"x\" x 3000, \"\\n\" for 1..6' >> AGENTS.md"
check 1 'always-loaded context is [0-9]+ bytes' "a new rule without paths: counts" \
  "perl -e 'print \"y\" x 5000, \"\\n\" for 1..1' > .claude/rules/new.md; perl -e 'print \"z\" x 3000, \"\\n\" for 1..4' >> AGENTS.md"
check 1 'tests.md is [0-9]+ bytes \(max 6144' "rule over 6 KB" "perl -e 'print \"x\" x 4000, \"\\n\" for 1..2' >> .claude/rules/tests.md"
# §9 required checks
check 1 "required check 'Verify \(scripts/verify.sh\)' is the name of 0 jobs" "renamed required job" \
  "edit 's/^    name: Verify \\(scripts\\/verify\\.sh\\)\$/    name: Verify/m' .github/workflows/ci.yml"
check 1 'is the name of 2 jobs' "two jobs with a required name" \
  "edit 's/^    name: Verify \\(scripts\\/verify\\.sh\\)\$/    name: Harness (hook self-test, invariants, shellcheck)/m' .github/workflows/ci.yml"
check 1 'required-checks.txt is missing' "required-checks.txt removed" "rm .github/required-checks.txt"

echo "test-check-harness: $pass passed, $fail failed"
(( fail == 0 ))
