#!/usr/bin/env bash
# scripts/test-check-ui-evidence.sh — self-test for scripts/check-ui-evidence.sh: fake changed-file lists, PR bodies
# and labels with the expected exit code. Run by scripts/verify.sh and the CI job "harness".
set -uo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
check="$root/scripts/check-ui-evidence.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

pass=0; fail=0
# case_ <want-exit> <label> <files ('\n'-separated)> <body> [labels]
case_() {
  local want="$1" label="$2" files="$3" body="$4" labels="${5:-}" got out
  printf '%b\n' "$files" >"$tmp/files"
  printf '%s\n' "$body" >"$tmp/body"
  out="$("$check" "$tmp/files" "$tmp/body" "$labels" 2>&1)"; got=$?
  if [[ "$got" == "$want" ]]; then
    pass=$((pass + 1)); printf '  ok    exit=%s  %s\n' "$got" "$label"
  else
    fail=$((fail + 1)); printf '  FAIL  exit=%s want=%s  %s\n' "$got" "$want" "$label"
    printf '%s\n' "$out" | head -n 6 | sed 's/^/        │ /'
  fi
}

img='![chat](https://example.com/evidence/chat.png)'
case_ 0 "backend-only PR needs no screenshot" "bot/agent.py\ntests/test_router.py" "plain body"
case_ 0 "harness-only PR needs no screenshot" ".claude/hooks/block-dangerous.sh" "plain body"
case_ 1 "a web/ change without a screenshot" "web/index.html" "Changed the header"
case_ 1 "a component without a screenshot" "src/components/Chat.tsx" "body"
case_ 1 "a stylesheet without a screenshot" "static/app.css" "body"
case_ 1 "an image path in prose is not a link" "web/index.html" "see evidence/chat.png locally"
case_ 1 "another label does not skip" "web/index.html" "body" "documentation,ui"
case_ 0 "markdown image passes" "web/index.html" "$img"
case_ 0 "html img (GitHub drag-and-drop) passes" "src/components/Chat.tsx" '<img width="300" src="https://example.com/a" />'
case_ 0 "link to a webp passes" "web/app.vue" "Screenshot: https://example.com/shot.webp"
case_ 0 "label no-visual-change skips" "web/index.html" "Typo in a comment only" "bug,no-visual-change"
if "$check" >/dev/null 2>&1; then fail=$((fail + 1)); echo "  FAIL  no arguments must be a usage error"; else
  pass=$((pass + 1)); echo "  ok    exit=2  usage error without arguments"; fi

echo "test-check-ui-evidence: $pass passed, $fail failed"
(( fail == 0 ))
