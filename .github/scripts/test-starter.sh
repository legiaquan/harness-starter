#!/usr/bin/env bash
# .github/scripts/test-starter.sh — checks this template repo (run by .github/workflows/template-test.yml).
#   .github/scripts/test-starter.sh static        shellcheck, JSON/YAML, settings → hooks, hooks on fake stdin,
#                                                  the harness's own checks (check-harness.sh with this .gitignore,
#                                                  hook selftest, stop-gate scenarios, mutation test)
#   .github/scripts/test-starter.sh init <lang>    run scripts/init.sh in a scratch copy for each safety level,
#                                                  then run the chosen scripts/verify.sh --quick there
# Needs jq, python3 with PyYAML, shellcheck. Works with bash 3.2 (macOS).
set -euo pipefail

root="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$root"
fails=0
pass() { printf '  ok   %s\n' "$1"; }
fail() {
  printf '  FAIL %s\n' "$1" >&2
  fails=$((fails + 1))
}
finish() {
  echo
  if [ "$fails" -gt 0 ]; then
    echo "test-starter: $fails failure(s)" >&2
    exit 1
  fi
  echo "test-starter: GREEN"
}
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

static() {
  echo "== shellcheck"
  while IFS= read -r f; do
    if shellcheck -x "$f"; then pass "$f"; else fail "shellcheck $f"; fi
  done < <(find . -name '*.sh' -type f -not -path './.git/*' | sort)

  echo "== JSON (JSONC for devcontainer.json)"
  while IFS= read -r f; do
    case "$f" in
      *devcontainer.json) sed -e 's|^[[:space:]]*//.*$||' -e 's|[[:space:]]// .*$||' "$f" >"$tmp/j" ;;
      *) cp "$f" "$tmp/j" ;;
    esac
    if jq empty "$tmp/j" 2>/dev/null; then pass "$f"; else fail "invalid JSON: $f"; fi
  done < <(find . -name '*.json' -type f -not -path './.git/*' | sort)

  echo "== YAML"
  while IFS= read -r f; do
    if python3 -c 'import sys, yaml; list(yaml.safe_load_all(open(sys.argv[1])))' "$f"; then pass "$f"; else fail "invalid YAML: $f"; fi
  done < <(find . \( -name '*.yml' -o -name '*.yaml' \) -type f -not -path './.git/*' | sort)

  echo "== Executable bits"
  while IFS= read -r f; do
    [ -x "$f" ] || fail "$f is not executable (chmod +x, and git update-index --chmod=+x)"
  done < <(find . -name '*.sh' -type f -not -path './.git/*')
  pass "every .sh is executable"

  echo "== Every settings file points only to hooks that exist"
  while IFS= read -r s; do
    while IFS= read -r h; do
      [ -x ".claude/hooks/$h" ] || fail "$s points to a missing hook: $h"
    done < <(jq -r '.. | .command? // empty' "$s" | grep -oE '\.claude/hooks/[A-Za-z0-9_.-]+' | sed 's|.*/||')
  done < <(find . -name 'settings*.json' -type f -not -path './.git/*' | sort)
  pass "settings → hooks"

  echo "== Hooks on fake stdin"
  expect() {
    local want=$1 hook=$2 json=$3 got=0
    (cd "$tmp" && CLAUDE_PROJECT_DIR="$tmp" "$root/.claude/hooks/$hook" <<<"$json" >/dev/null 2>"$tmp/err") || got=$?
    if [ "$got" = "$want" ]; then pass "$hook ← $(jq -c '.tool_input' <<<"$json") → $got"; else
      fail "$hook ← $json: wanted exit $want, got $got ($(head -c 200 "$tmp/err"))"
    fi
  }
  bash_cmd() { jq -nc --arg c "$1" '{tool_name:"Bash",tool_input:{command:$c}}'; }
  edit_file() { jq -nc --arg f "$1" '{tool_name:"Edit",tool_input:{file_path:$f}}'; }
  for c in 'rm -rf build' 'git push --force origin main' 'cat .env'; do expect 2 block-dangerous.sh "$(bash_cmd "$c")"; done
  for c in 'ls -la' 'git push origin feat/x' 'cat .env.example'; do expect 0 block-dangerous.sh "$(bash_cmd "$c")"; done
  expect 2 protect-files.sh "$(edit_file "$tmp/.env")"
  expect 0 protect-files.sh "$(edit_file "$tmp/src/app.py")"
  printf '{"a": 1,}\n' >"$tmp/bad.json"
  printf '{"a": 1}\n' >"$tmp/good.json"
  expect 2 lint-on-edit.sh "$(edit_file "$tmp/bad.json")"
  expect 0 lint-on-edit.sh "$(edit_file "$tmp/good.json")"

  echo "== The harness's own checks (check-harness.sh sees this repo's real .gitignore)"
  for c in scripts/check-harness.sh .claude/hooks/selftest.sh scripts/test-stop-gate.sh scripts/test-check-ui-evidence.sh \
    scripts/test-check-harness.sh; do
    if "$c" >"$tmp/out" 2>&1; then pass "$c ($(tail -n 1 "$tmp/out"))"; else
      fail "$c: $(grep -v '^  ok ' "$tmp/out" | tail -n 15)"
    fi
  done
}

init_lang() {
  local lang=$1 safety
  for safety in safe balanced autonomous; do
    echo "== init.sh --lang $lang --safety $safety"
    local dir="$tmp/$lang-$safety"
    mkdir -p "$dir"
    # a fresh "Use this template" copy, without .git
    tar --exclude=.git -cf - . | (cd "$dir" && tar -xf -)
    if (cd "$dir" && scripts/init.sh --lang "$lang" --safety "$safety" --yes >"$tmp/out" 2>&1); then pass "init.sh exit 0"; else
      fail "init.sh failed: $(cat "$tmp/out")"
      continue
    fi
    if cmp -s "$dir/scripts/verify.sh" "variants/verify/$lang/verify.sh"; then pass "scripts/verify.sh = $lang"; else fail "scripts/verify.sh is not the $lang variant"; fi
    if cmp -s "$dir/.claude/settings.json" "variants/settings/$safety/settings.json"; then pass ".claude/settings.json = $safety"; else fail ".claude/settings.json is not the $safety variant"; fi
    if [ -x "$dir/scripts/verify.sh" ] && [ -x "$dir/.claude/hooks/block-dangerous.sh" ]; then pass "executable"; else fail "verify.sh or hooks not executable"; fi
    if (cd "$dir" && scripts/verify.sh --quick >"$tmp/out" 2>&1); then pass "verify.sh --quick is green on the bare template"; else
      fail "verify.sh --quick: $(tail -20 "$tmp/out")"
    fi
  done
  echo "== init.sh --web --prune"
  local dir="$tmp/$lang-web"
  mkdir -p "$dir"
  tar --exclude=.git -cf - . | (cd "$dir" && tar -xf -)
  if (cd "$dir" && scripts/init.sh --lang "$lang" --web --prune --yes >"$tmp/out" 2>&1); then pass "init.sh --web --prune exit 0"; else fail "init.sh --web --prune: $(cat "$tmp/out")"; fi
  if [ ! -e "$dir/variants" ] && [ ! -e "$dir/.github/workflows/template-test.yml" ]; then pass "pruned starter-only files"; else fail "--prune left starter files"; fi
  if cmp -s "$dir/CLAUDE.md" variants/web-frontend/CLAUDE.md; then pass "web CLAUDE.md copied"; else fail "web CLAUDE.md not copied"; fi
  if (cd "$dir" && scripts/init.sh --yes >/dev/null 2>&1); then fail "init.sh should refuse after --prune"; else pass "init.sh refuses after --prune"; fi
  if scripts/init.sh --lang cobol --yes >/dev/null 2>&1; then fail "init.sh accepted --lang cobol"; else pass "init.sh rejects an unknown language"; fi
}

case "${1:-static}" in
  static) static ;;
  init) init_lang "${2:?usage: test-starter.sh init python|node|go}" ;;
  *) echo "usage: $0 static | init <lang>" >&2; exit 2 ;;
esac
finish
