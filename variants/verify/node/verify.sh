#!/usr/bin/env bash
# scripts/verify.sh (Node.js / TypeScript variant) — Definition of Done: one command, green or red.
# The Stop hook, skills, CI and humans all call this same script, so "done" has exactly one meaning.
#   scripts/verify.sh           # full (used by CI)
#   scripts/verify.sh --quick   # skips the slow parts (build, e2e), for the Stop hook (under ~1 minute)
# Steps the project doesn't have yet (no package.json, no "test" script) are skipped and print "skipped", never a fake green.
set -euo pipefail

cd "$(dirname "$0")/.."

quick=false
[ "${1:-}" = "--quick" ] && quick=true

step() { printf '\n==> %s\n' "$1"; }
skip() { printf '    skipped: %s\n' "$1"; }
have() { command -v "$1" >/dev/null 2>&1; }
# has_script <name>: package.json defines that npm script
has_script() { node -e 'process.exit(require("./package.json").scripts?.[process.argv[1]] ? 0 : 1)' "$1"; }

if [ -f package.json ]; then
  have node || {
    echo "node is missing: install Node.js 20+" >&2
    exit 1
  }
  if [ ! -d node_modules ]; then
    step "Install dependencies (npm ci)"
    npm ci
  fi
fi

step "Lint"
if [ -f package.json ] && has_script lint; then npm run --silent lint; else skip "no \"lint\" script in package.json"; fi

step "Type check"
if [ -f package.json ] && has_script typecheck; then
  npm run --silent typecheck
elif [ -f tsconfig.json ] && [ -x node_modules/.bin/tsc ]; then
  node_modules/.bin/tsc --noEmit
else
  skip "no \"typecheck\" script or tsconfig.json"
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

step "Unit tests"
if [ -f package.json ] && has_script test; then npm test --silent; else skip "no \"test\" script in package.json"; fi

step "Build"
if $quick; then
  skip "--quick"
elif [ -f package.json ] && has_script build; then
  npm run --silent build
else
  skip "no \"build\" script in package.json"
fi

step "End-to-end (Playwright)"
if $quick; then
  skip "--quick"
elif [ -f package.json ] && has_script e2e; then
  npm run --silent e2e
else
  skip "no \"e2e\" script in package.json"
fi

printf '\nverify.sh: GREEN\n'
