# Lessons log (archive)

<!-- Every time the agent (Claude Code) or the chatbot gets something wrong, add ONE line at the top of the "Log" section.
     A mistake counts as fixed only when there is a guard against it coming back (test, eval, hook, guardrail...).
     This file is the full story and is NOT loaded into every session (it would grow without bound and eat context).
     The short rule (one line, with what enforces it) goes in .claude/rules/lessons-learned.md, which IS always loaded.
     Review regularly: rules that have become hooks/evals get removed from CLAUDE.md; assumptions that stopped holding get noted. -->

Format: `YYYY-MM-DD · mistake · cause (what the harness was missing) · constraint level · guard added (file)`

Constraint levels: 1 a line in CLAUDE.md/AGENTS.md · 2 rule/skill · 3 test/eval · 4 hook/guardrail/CI · 5 generator/schema

## Log

- 2026-12-04 · review of the allowlist commit: `cat .env.local; echo done`, `cat .env.local|head`, `cat $'.env.local'`, `cat .env.{local,prod}`, `cat .env.lo\cal` and `cat .ENV.LOCAL` got through, and `git commit -m "mention .env.local"` was blocked · the check split the command with `tr` on a hand-picked set of characters, so it read the command differently from the shell · 4 · `lib/shell-words.sh` (quote-aware words and segments, ANSI-C, backslashes, braces), case-insensitive names, commit/gh message arguments treated as text; selftest cases for each and a before/after table in the PR
- 2026-12-04 · `keytool`, `diff`, `dd`, `git show HEAD:.env.production`, `cat certs/*.pem`, `cat .env*`, `cat "server".pem` read secret files past the guard · missing check: the guard listed "reader" commands (never complete) and matched literal names only · 4 · `block-dangerous.sh` allowlist (a segment naming a secret file may only be `ls/test/stat/git status|check-ignore|ls-files`; `$(...)`, backticks, `xargs`, `find -exec` next to one are blocked), quotes removed before matching, unquoted globs tested against sample secret names; selftest cases for each
- 2026-12-04 · hooks allowed everything when jq was missing; the implementer ran on a cheaper model than the work needed; learned rules lived only in this long log, which no session loads; the stop gate went red on other agents' files; `Read(./.env.*)` also hid `.env.example` · missing check · 4 · `lib/require-jq.sh` + selftest `nojq-*` cases, `scripts/check-harness.sh` (model rules, byte caps, lessons format, secrets, CI), branch-scoped `stop-gate.sh` (`scripts/test-stop-gate.sh`), lessons split into `.claude/rules/lessons-learned.md` + this archive
- 2026-12-01 · agent said "done" while tests were red · missing check · 4 · Stop hook runs `scripts/verify.sh` (`.claude/hooks/stop-gate.sh`)
- 2026-11-28 · bot promised a refund for an order older than 30 days · missing constraint · 4 · guardrail blocks "refund" until `check_refund_policy` has been called + eval `evals/cases/refund-policy.yaml`

## Assumptions (review when changing models)

- A 7B model classifies intent well enough (≥ 0.9 on `evals/cases/router-*.yaml`). Review: every time the router model changes.
