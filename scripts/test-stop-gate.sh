#!/usr/bin/env bash
# scripts/test-stop-gate.sh — scenario test for .claude/hooks/stop-gate.sh in throwaway git repos.
# The gate must look only at what THIS branch and THIS worktree changed: new commits on main or another agent's
# worktree never make it red, and file names with spaces are read correctly. A green run is cached until something
# changes; a red one never is; one command listed under two globs runs once. Run by scripts/verify.sh and CI.
# Usage: scripts/test-stop-gate.sh [repo-root]   (default: the repo this script is in; the gate is <root>/.claude/hooks)
set -uo pipefail

root="$(cd "${1:-$(dirname "${BASH_SOURCE[0]}")/..}" && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
# The scenarios test the engine (which paths count as "changed"), not this repo's CHECKS: they run on a copy of the gate
# whose CHECKS block is one catch-all entry, so a repo can set its own CHECKS without breaking this test.
gate="$tmp/gate/.claude/hooks/stop-gate.sh"
mkdir -p "$tmp/gate/.claude/hooks"
cp -R "$root/.claude/hooks/lib" "$tmp/gate/.claude/hooks/lib"
awk '/^CHECKS=\(/ { print; print "  '\''*|.|scripts/verify.sh --quick'\''"; skip = 1; next }
  skip && /^\)/ { skip = 0 } skip { next } { print }' "$root/.claude/hooks/stop-gate.sh" >"$gate"
chmod +x "$gate"
grep -qF "'*|.|scripts/verify.sh --quick'" "$gate" || { echo "test-stop-gate: could not rewrite CHECKS in a copy" >&2; exit 1; }
pass=0; fail=0
stop_json='{"hook_event_name":"Stop","stop_hook_active":false}'

# expect <want-exit> <label> <dir> [stderr must contain]
expect() {
  local want=$1 label=$2 dir=$3 needle=${4:-} got=0
  (cd "$dir" && CLAUDE_PROJECT_DIR="$dir" "$gate" <<<"$stop_json" >"$tmp/out" 2>"$tmp/err") || got=$?
  if [[ "$got" == "$want" ]] && { [[ -z "$needle" ]] || grep -qF -- "$needle" "$tmp/err"; }; then
    pass=$((pass + 1)); printf '  ok    exit=%s  %s\n' "$got" "$label"
  else
    fail=$((fail + 1)); printf '  FAIL  exit=%s want=%s  %s\n' "$got" "$want" "$label"
    head -n 6 "$tmp/err" | sed 's/^/        │ /'
  fi
}

g() { git -C "$1" -c user.name=t -c user.email=t@example.com -c commit.gpgsign=false "${@:2}"; }

# A repo whose verify.sh is always red: the gate blocks exactly when it decides something changed.
repo="$tmp/repo"
mkdir -p "$repo/scripts"
printf '#!/usr/bin/env bash\necho "1 failed: test_refund"\nexit 1\n' >"$repo/scripts/verify.sh"
chmod +x "$repo/scripts/verify.sh"
git init -q "$repo" && g "$repo" symbolic-ref HEAD refs/heads/main
g "$repo" add -A && g "$repo" commit -qm base

expect 0 "clean main: nothing changed, gate stays quiet" "$repo"
g "$repo" switch -qc feat/x
expect 0 "new branch without changes" "$repo"
g "$repo" switch -q main
echo x >"$repo/other.txt" && g "$repo" add -A && g "$repo" commit -qm "main moved on"
g "$repo" switch -q feat/x
expect 0 "a new commit on main is not this branch's change" "$repo"

# Another agent's worktree with uncommitted work: not ours.
g "$repo" worktree add -q -b feat/other "$tmp/wt2" main
echo dirty >"$tmp/wt2/theirs.txt"
expect 0 "another worktree's uncommitted file is ignored" "$repo"
expect 2 "...but that worktree's own gate sees it" "$tmp/wt2" "test_refund"

# This branch's own changes: committed (merge-base diff), staged, untracked, names with spaces.
mkdir -p "$repo/src"
echo a >"$repo/src/my file.py"
expect 2 "untracked file with a space in its name" "$repo" "still red"
g "$repo" add -A && g "$repo" commit -qm "feature work"
expect 2 "committed on this branch (merge-base diff)" "$repo" "test_refund"

# Glob matching on a path with spaces: a check scoped to src/ runs; one scoped to docs/ does not.
mkdir -p "$repo/.claude/hooks/lib" && cp "$root/.claude/hooks/lib/require-jq.sh" "$repo/.claude/hooks/lib/"
sed "s#^  '\\*|.|scripts/verify.sh --quick'#  'docs/*|.|scripts/verify.sh --quick'#" "$gate" >"$repo/.claude/hooks/stop-gate.sh"
chmod +x "$repo/.claude/hooks/stop-gate.sh"
g "$repo" add -A && g "$repo" commit -qm "scoped gate"
gate="$repo/.claude/hooks/stop-gate.sh"
expect 0 "a check scoped to docs/* does not run for src/ changes" "$repo"
mkdir -p "$repo/docs" && echo d >"$repo/docs/a b.md"
expect 2 "a check scoped to docs/* runs for 'docs/a b.md'" "$repo" "test_refund"

# The pass cache: a green verify.sh that counts its runs (the counter lives outside the repo, so it is not a change).
gate="$tmp/gate/.claude/hooks/stop-gate.sh"
green="$tmp/green"
mkdir -p "$green/scripts"
printf '#!/usr/bin/env bash\necho run >>"%s/runs"\n[[ -e "%s/red" ]] && { echo "1 failed: test_cache"; exit 1; }\nexit 0\n' "$tmp" "$tmp" \
  >"$green/scripts/verify.sh"
chmod +x "$green/scripts/verify.sh"
git init -q "$green" && g "$green" symbolic-ref HEAD refs/heads/main
g "$green" add -A && g "$green" commit -qm base && g "$green" switch -qc feat/cache
runs() { [[ -f "$tmp/runs" ]] && wc -l <"$tmp/runs" | tr -d ' ' || echo 0; }
# expect_runs <want-exit> <want-runs> <label>
expect_runs() {
  expect "$1" "$3" "$green"
  [[ "$(runs)" == "$2" ]] || { fail=$((fail + 1)); printf '  FAIL  verify.sh ran %s times, want %s  %s\n' "$(runs)" "$2" "$3"; }
}
echo a >"$green/a.txt"
expect_runs 0 1 "green: the check runs once"
expect_runs 0 1 "...and a second stop with nothing new does not re-run it (cached)"
echo b >>"$green/a.txt"
expect_runs 0 2 "an untracked file's content changed: runs again"
g "$green" add -A && g "$green" commit -qm work
expect_runs 0 3 "committed (HEAD moved): runs again"
echo c >>"$green/scripts/verify.sh"
expect_runs 0 4 "a tracked file edited: runs again"
touch "$tmp/red" && echo d >>"$green/a.txt"
expect_runs 2 5 "red: blocks"
expect_runs 2 6 "...and a red run is never cached: the next stop runs it again"
rm -f "$tmp/red"
expect_runs 0 7 "green again"
awk '{ print } /^  \047\*\|\.\|scripts\/verify\.sh --quick\047$/ { print "  \047a.txt|.|scripts/verify.sh --quick\047" }' "$gate" \
  >"$tmp/gate/.claude/hooks/stop-gate2.sh"
chmod +x "$tmp/gate/.claude/hooks/stop-gate2.sh" && gate="$tmp/gate/.claude/hooks/stop-gate2.sh"
grep -c 'scripts/verify.sh --quick' "$gate" | grep -qx 2 || { fail=$((fail + 1)); echo "  FAIL  could not add a second CHECKS entry"; }
echo e >>"$green/a.txt"
expect_runs 0 8 "one command under two matching globs runs once"

echo "test-stop-gate: $pass passed, $fail failed"
(( fail == 0 ))
