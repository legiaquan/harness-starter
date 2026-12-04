#!/usr/bin/env bash
# scripts/check-pr-contract.sh — the orchestrator profile's measurement contract, checked in CI on every PR:
#   - the PR title starts with a bot prefix (the PREFIXES list of .claude/hooks/gh-comment-guard.sh), so metrics can
#     count PRs per bot;
#   - every commit of the PR has a trailer `Co-Authored-By: Claude <Model> <...>`, so metrics can count work per model.
# Env: PR_TITLE, BASE_SHA, HEAD_SHA (set by .github/workflows/pr-contract.yml). Exit 1 with the reasons when broken.
# Usage: PR_TITLE="..." BASE_SHA=<sha> HEAD_SHA=<sha> scripts/check-pr-contract.sh
set -uo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
guard="$root/.claude/hooks/gh-comment-guard.sh"
: "${PR_TITLE:?PR_TITLE is required}" "${BASE_SHA:?BASE_SHA is required}" "${HEAD_SHA:?HEAD_SHA is required}"
[[ -f "$guard" ]] || { echo "check-pr-contract: $guard is missing (orchestrator profile not applied?)"; exit 1; }
# The prefix list is the single-quoted PREFIXES='...' block of the guard's CONFIG (one per line).
prefixes="$(awk '/^PREFIXES=\047/ { p = 1; sub(/^PREFIXES=\047/, "") } p { e = sub(/\047$/, ""); print; if (e) exit }' "$guard")"
norm() { local s="$1"; printf '%s' "${s//$'\xEF\xB8\x8F'/}"; } # U+FE0F after an emoji is optional
bad=0
title="$(norm "$PR_TITLE")"
ok=0
while IFS= read -r p; do
  [[ -z "$p" ]] && continue
  p="$(norm "$p")"
  [[ "$title" == "$p"* ]] && ok=1
done <<<"$prefixes"
if ((ok)); then echo "ok    PR title starts with a bot prefix"; else
  echo "FAIL  PR title must start with a bot prefix (.claude/hooks/gh-comment-guard.sh): '${PR_TITLE:0:60}'"; bad=1
fi
n=0
while IFS= read -r sha; do
  [[ -z "$sha" ]] && continue
  n=$((n + 1))
  if ! git -C "$root" log -1 --format=%B "$sha" | grep -Eq '^Co-Authored-By: Claude [^<]+<[^>]+>[[:space:]]*$'; then
    echo "FAIL  commit ${sha:0:7} has no 'Co-Authored-By: Claude <Model> <address>' trailer: $(git -C "$root" log -1 --format=%s "$sha" | cut -c1-60)"
    bad=1
  fi
done < <(git -C "$root" rev-list --no-merges "$BASE_SHA..$HEAD_SHA")
((bad)) || echo "ok    $n commit(s) carry the Co-Authored-By: Claude trailer"
exit "$bad"
