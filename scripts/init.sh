#!/usr/bin/env bash
# scripts/init.sh — set up this harness starter for your project, once, right after "Use this template".
#   scripts/init.sh                                   # asks two questions (language, safety level)
#   scripts/init.sh --lang node --safety safe --yes   # no questions (CI, scripts)
# What it does:
#   1. copies the verify.sh for your language to scripts/verify.sh  (variants/verify/<lang>/)
#   2. copies the settings for your safety level to .claude/settings.json  (variants/settings/<level>/)
#   3. --web: copies the web-frontend CLAUDE.md (and its settings at the balanced level)
#   4. makes hooks and scripts executable, checks jq / shellcheck / claude
#   5. --prune: deletes the files that only matter to the starter repo itself (variants/, its CI, CHANGELOG...)
# Safe to run again: it only overwrites the files listed above. Works with the bash 3.2 that ships with macOS.
set -euo pipefail

cd "$(dirname "$0")/.."

usage() {
  cat <<'USAGE'
Usage: scripts/init.sh [--lang python|node|go] [--safety safe|balanced|autonomous] [--web] [--prune] [--yes]

  --lang     language of your project; picks scripts/verify.sh            (default: python)
  --safety   how much the agent may do without asking; picks .claude/settings.json (default: balanced)
               safe        ask before any git/python, no network, Read of secret files blocked
               balanced    allow tests/lint, ask before push and installs (the default)
               autonomous  accept edits, broad allow list: only inside a devcontainer or sandbox
  --web      web front-end project: use the web-frontend CLAUDE.md example
  --prune    delete starter-only files (variants/, template CI, CHANGELOG.md, CODEOWNERS, issue templates...)
  --yes      don't ask anything; use flags or defaults
USAGE
}

lang=""
safety=""
web=false
prune=false
yes=false
while [ $# -gt 0 ]; do
  case "$1" in
    --lang) lang="${2:-}"; shift 2 ;;
    --lang=*) lang="${1#*=}"; shift ;;
    --safety) safety="${2:-}"; shift 2 ;;
    --safety=*) safety="${1#*=}"; shift ;;
    --web) web=true; shift ;;
    --prune) prune=true; shift ;;
    --yes | -y) yes=true; shift ;;
    -h | --help) usage; exit 0 ;;
    *) echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
  esac
done

# ask "<question>" "<default>" "<choice> <choice>..." → prints the answer
ask() {
  local question=$1 default=$2 choices=$3 answer=""
  if ! $yes && [ -t 0 ]; then
    printf '%s [%s] (%s): ' "$question" "$default" "${choices// /\/}" >&2
    read -r answer || true
  fi
  printf '%s' "${answer:-$default}"
}

[ -n "$lang" ] || lang=$(ask "Project language" python "python node go")
[ -n "$safety" ] || safety=$(ask "Safety level" balanced "safe balanced autonomous")
lang=$(printf '%s' "$lang" | tr '[:upper:]' '[:lower:]')
safety=$(printf '%s' "$safety" | tr '[:upper:]' '[:lower:]')

case "$lang" in python | node | go) ;; *) echo "--lang must be python, node or go (got: $lang)" >&2; exit 2 ;; esac
case "$safety" in safe | balanced | autonomous) ;; *) echo "--safety must be safe, balanced or autonomous (got: $safety)" >&2; exit 2 ;; esac

if [ ! -d variants ]; then
  echo "variants/ is gone (already pruned?), nothing to copy. Edit scripts/verify.sh and .claude/settings.json by hand." >&2
  exit 1
fi

# copy <from> <to>
copy() {
  if [ ! -f "$1" ]; then
    echo "Missing $1: is this a complete copy of the starter?" >&2
    exit 1
  fi
  mkdir -p "$(dirname "$2")"
  cp "$1" "$2"
  printf '  %-28s <- %s\n' "$2" "$1"
}

echo "Setting up the harness: language=$lang, safety=$safety$($web && echo ', web front-end')"
copy "variants/verify/$lang/verify.sh" scripts/verify.sh
if $web && [ "$safety" = balanced ]; then
  copy variants/web-frontend/settings.json .claude/settings.json
else
  copy "variants/settings/$safety/settings.json" .claude/settings.json
  if $web; then echo "  note: web-frontend settings exist only for the balanced level; kept $safety"; fi
fi
if $web; then copy variants/web-frontend/CLAUDE.md CLAUDE.md; fi

chmod +x scripts/*.sh .claude/hooks/*.sh
echo "  chmod +x scripts/*.sh .claude/hooks/*.sh"

echo
echo "Checking tools"
missing=0
check_tool() {
  local name=$1 need=$2 hint=$3
  if command -v "$name" >/dev/null 2>&1; then
    printf '  ok       %s\n' "$name"
  else
    printf '  %-8s %s: %s\n' "$need" "$name" "$hint"
    if [ "$need" = MISSING ]; then missing=1; fi
  fi
}
check_tool jq MISSING "the hooks read JSON from stdin with jq. Install: brew install jq / apt-get install jq"
check_tool shellcheck optional "lint for hooks and verify.sh. Install: brew install shellcheck / apt-get install shellcheck"
check_tool claude optional "Claude Code CLI: npm install -g @anthropic-ai/claude-code"
case "$lang" in
  python) check_tool ruff optional "verify.sh needs it: pip install ruff" ;;
  node) check_tool node optional "verify.sh needs Node.js 20+" ;;
  go) check_tool go optional "verify.sh needs Go: https://go.dev/dl/" ;;
esac

if command -v jq >/dev/null 2>&1; then
  jq empty .claude/settings.json || {
    echo ".claude/settings.json is not valid JSON" >&2
    exit 1
  }
fi

if $prune; then
  echo
  echo "Pruning starter-only files"
  for p in variants VARIANTS.md CHANGELOG.md CONTRIBUTING.md CODE_OF_CONDUCT.md SECURITY.md \
    .github/CODEOWNERS .github/ISSUE_TEMPLATE .github/pull_request_template.md \
    .github/workflows/template-test.yml .github/scripts .github/assets .github/manifest.json; do
    if [ -e "$p" ]; then
      rm -r "$p"
      echo "  removed $p"
    fi
  done
fi

cat <<NEXT

Done. Next steps:
  1. Edit CLAUDE.md and AGENTS.md: replace the example project's commands, map and surprises with yours.
  2. Run scripts/verify.sh once; make it green, then commit.
  3. Start Claude Code in this folder (claude) and run /hooks to see the hooks it loaded.
$($prune || echo "  4. When you're happy: scripts/init.sh --prune --yes removes variants/ and the starter-only files.")
$($prune && echo "  4. Replace README.md and LICENSE with your project's own.")
Handbook: https://harness-engineering.camguide.app/harness-structure/
NEXT
[ "$missing" -eq 0 ] || echo "jq is required: the hooks block nothing without it." >&2
exit "$missing"
