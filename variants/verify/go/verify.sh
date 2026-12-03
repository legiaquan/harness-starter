#!/usr/bin/env bash
# scripts/verify.sh (Go variant) — Definition of Done: one command, green or red.
# The Stop hook, skills, CI and humans all call this same script, so "done" has exactly one meaning.
#   scripts/verify.sh           # full (used by CI): race detector on
#   scripts/verify.sh --quick   # go test -short, no race detector, for the Stop hook (under ~1 minute)
# Steps the project doesn't have yet (no go.mod) are skipped and print "skipped", never a fake green.
set -euo pipefail

cd "$(dirname "$0")/.."

quick=false
[ "${1:-}" = "--quick" ] && quick=true

step() { printf '\n==> %s\n' "$1"; }
skip() { printf '    skipped: %s\n' "$1"; }
have() { command -v "$1" >/dev/null 2>&1; }

gomod=false
if [ -f go.mod ]; then
  gomod=true
  have go || {
    echo "go is missing: https://go.dev/dl/" >&2
    exit 1
  }
fi

step "Format (gofmt)"
if $gomod; then
  unformatted=$(gofmt -l .)
  if [ -n "$unformatted" ]; then
    echo "Not formatted, run: gofmt -w ." >&2
    echo "$unformatted" >&2
    exit 1
  fi
else
  skip "no go.mod yet"
fi

step "Vet (go vet)"
if $gomod; then go vet ./...; else skip "no go.mod yet"; fi

step "Static analysis (staticcheck)"
if $gomod && have staticcheck; then
  staticcheck ./...
elif $gomod; then
  skip "staticcheck not installed: go install honnef.co/go/tools/cmd/staticcheck@latest"
else
  skip "no go.mod yet"
fi

step "Harness (invariants, hook self-test, stop gate, ui-evidence check)"
# The same harness checks as the CI job "harness": local "done" and CI "done" mean the same thing.
# The mutation test of check-harness.sh is slower and only runs in the full run (CI).
harness_checks=(scripts/check-harness.sh .claude/hooks/selftest.sh scripts/test-stop-gate.sh scripts/test-check-ui-evidence.sh)
$quick || harness_checks+=(scripts/test-check-harness.sh)
for t in "${harness_checks[@]}"; do
  [ -x "$t" ] || continue
  out=$("$t" 2>&1) || {
    printf '%s\n' "$out" | grep -v '^  ok ' >&2
    echo "$t failed" >&2
    exit 1
  }
  printf '    %s\n' "$(printf '%s\n' "$out" | tail -n 1)"
done

step "Shell scripts (shellcheck)"
if have shellcheck; then
  dirs=()
  for d in scripts .claude/hooks; do
    if [ -d "$d" ]; then dirs+=("$d"); fi
  done
  if [ "${#dirs[@]}" -gt 0 ]; then
    find "${dirs[@]}" -name '*.sh' -exec shellcheck {} +
  fi
else
  skip "shellcheck not installed"
fi

step "Tests (go test)"
if $gomod; then
  if $quick; then go test -short ./...; else go test -race ./...; fi
else
  skip "no go.mod yet"
fi

printf '\nverify.sh: GREEN\n'
