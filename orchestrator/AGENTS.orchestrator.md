<!-- orchestrator-profile:start (orchestrator/apply.sh writes this block; edit orchestrator/AGENTS.orchestrator.md and re-run it) -->
## Working as a dispatched worker (orchestrator profile)
- A coordinator bot gave you the task. Questions and blockers go back to it, never to a human directly:
  `BLOCKED: <one question>`, then what you tried, the options and your recommendation.
- Done = the harness gate: `scripts/verify.sh` green locally, CI green, every point of `docs/review-checklist.md`
  answered. The review bot reads the same checklist.
- The merge gate is branch protection (the checks in `.github/required-checks.txt` plus the review bot's status).
  Never merge your own PR and never turn on auto-merge.
- Every PR title, PR and issue comment, review and issue starts with your bot prefix (`.claude/hooks/gh-comment-guard.sh`).
  Release notes and squash-merge messages do not: they carry the model trailer and the PR link.
- Model: a worker that writes code runs on a strong model (`opus`); the dispatch sets it, never prompt text.
- The spec you were given is an approved plan: skip brainstorming. You are already in your own worktree: don't make another.
<!-- orchestrator-profile:end -->
