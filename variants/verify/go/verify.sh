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
