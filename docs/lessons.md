# Lessons log

<!-- Every time the agent (Claude Code) or the chatbot gets something wrong, add ONE line at the top of the "Log" section.
     A mistake counts as fixed only when there is a guard against it coming back (test, eval, hook, guardrail...).
     Review regularly: rules that have become hooks/evals get removed from CLAUDE.md; assumptions that stopped holding get noted. -->

Format: `YYYY-MM-DD · mistake · cause (what the harness was missing) · constraint level · guard added (file)`

Constraint levels: 1 a line in CLAUDE.md/AGENTS.md · 2 rule/skill · 3 test/eval · 4 hook/guardrail/CI · 5 generator/schema

## Log

- 2026-12-01 · agent said "done" while tests were red · missing check · 4 · Stop hook runs `scripts/verify.sh` (`.claude/hooks/stop-gate.sh`)
- 2026-11-28 · bot promised a refund for an order older than 30 days · missing constraint · 4 · guardrail blocks "refund" until `check_refund_policy` has been called + eval `evals/cases/refund-policy.yaml`

## Assumptions (review when changing models)

- A 7B model classifies intent well enough (≥ 0.9 on `evals/cases/router-*.yaml`). Review: every time the router model changes.
