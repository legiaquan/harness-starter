#!/usr/bin/env bash
# scripts/check-ui-evidence.sh — a PR that changes UI shows what it looks like: if it touches a UI path, its body
# must embed or link a screenshot. The label 'no-visual-change' skips the check on purpose (say why in the body).
# Run by .github/workflows/ui-evidence.yml; tested by scripts/test-check-ui-evidence.sh.
# Usage: scripts/check-ui-evidence.sh <changed-files.txt> <pr-body.md> [comma-separated labels]
# Exit 0 = ok or not needed; 1 = a UI change without a screenshot; 2 = usage error.
set -uo pipefail

# ============================== CONFIG ==============================
# Quote every entry with SINGLE quotes. Bash globs on the repo-relative path; * matches '/'. Set them to your UI paths.
UI_GLOBS=(
  'web/*'
  'ui/*'
  '*/ui/*'
  '*/components/*'
  '*.css'
  '*.scss'
  '*.html'
  '*.tsx'
  '*.jsx'
  '*.vue'
  '*.svelte'
)
SKIP_LABEL='no-visual-change'
# A markdown image, an HTML <img> (GitHub's drag-and-drop), or a link to an image file.
IMAGE_RE='!\[|<img[[:space:]]|https?://[^[:space:])"]+\.(png|jpe?g|webp|gif)([?#][^[:space:])"]*)?'
# ============================ END CONFIG ============================

(( $# >= 2 )) || { echo "usage: $0 <changed-files.txt> <pr-body.md> [labels]" >&2; exit 2; }
files="$1"; body_file="$2"; labels="${3:-}"
[[ -f "$files" && -f "$body_file" ]] || { echo "check-ui-evidence: missing input file" >&2; exit 2; }

ui_hits=""
while IFS= read -r p || [[ -n "$p" ]]; do
  [[ -z "$p" ]] && continue
  for g in "${UI_GLOBS[@]}"; do
    # shellcheck disable=SC2053 # intentional glob match
    if [[ "$p" == $g ]]; then ui_hits+="$p"$'\n'; break; fi
  done
done <"$files"

if [[ -z "$ui_hits" ]]; then
  echo "ui-evidence: no UI files changed; no screenshot needed."
  exit 0
fi
echo "ui-evidence: UI files changed:"
head -n 10 <<<"$ui_hits" | sed 's/^/  /'

if [[ ",${labels// /}," == *",$SKIP_LABEL,"* ]]; then
  echo "ui-evidence: label '$SKIP_LABEL' set; skipped on purpose."
  exit 0
fi
body="$(cat "$body_file")"
if grep -Eq "$IMAGE_RE" <<<"$body"; then
  echo "ui-evidence: the PR body has a screenshot. OK."
  exit 0
fi
echo "ui-evidence: FAIL. This PR changes UI but its body has no screenshot. Add one (drag the image into the PR" \
  "body, or ![what](link) from qa-evidence), or add the label '$SKIP_LABEL' and say why nothing visible changed."
exit 1
