#!/usr/bin/env bash
# scripts/verify.sh — Definition of Done: one command, green or red.
# The Stop hook, skills, CI and humans all call this same script, so "done" has exactly one meaning.
#   scripts/verify.sh           # full (used by CI)
#   scripts/verify.sh --quick   # skips the slow parts, for the Stop hook (under ~1 minute)
# Steps the project doesn't have yet (no tests/, no evals/) are skipped and print "skipped", never a fake green.
set -euo pipefail

cd "$(dirname "$0")/.."

quick=false
[ "${1:-}" = "--quick" ] && quick=true

step() { printf '\n==> %s\n' "$1"; }
skip() { printf '    skipped: %s\n' "$1"; }
have() { command -v "$1" >/dev/null 2>&1; }

step "Lint (ruff)"
if have ruff; then
  ruff check .
  ruff format --check .
else
  echo "ruff is missing: pip install ruff" >&2
  exit 1
fi

step "Type check (mypy)"
if [ -d bot ]; then
  if have mypy; then mypy bot/; else skip "mypy not installed"; fi
else
  skip "no bot/ yet"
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

step "Tests (pytest)"
if [ -d tests ]; then
  pytest -q
else
  skip "no tests/ yet"
fi

step "Every scenario has an eval case"
if [ -d bot/scenarios ]; then
  missing=0
  for f in bot/scenarios/*.yaml; do
    [ -e "$f" ] || continue
    name=$(basename "$f")
    if [ ! -f "evals/cases/$name" ]; then
      echo "Missing evals/cases/$name for scenario $f" >&2
      missing=1
    fi
  done
  [ "$missing" -eq 0 ]
else
  skip "no bot/scenarios/ yet"
fi

step "Bot behaviour evals"
if [ -f evals/run.py ]; then
  if $quick; then python evals/run.py --quick; else python evals/run.py --k 3; fi
else
  skip "no evals/run.py yet"
fi

printf '\nverify.sh: GREEN\n'
