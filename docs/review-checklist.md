# Review checklist

<!-- The one checklist for reviewing a change: the `reviewer` subagent uses it on the branch before the PR opens,
     and human (or bot) reviewers use the same file on the PR. Add a line when a review misses something real. -->

Cite `file:line` for every finding; mark what you could not check as UNVERIFIED.
Severity: **must-fix** (blocks merge) · **should-fix** · **nit**.

## 1. Scope and correctness
- The diff does what the plan/PR says, and nothing else (no drive-by refactors, no unrelated files).
- Edge cases: empty/None input, first run, retries, timeouts, concurrent requests, a tool that errors.
- Errors from tools return `{error, hint}`; nothing swallows an exception silently.

## 2. Tests and guardrails
- New logic has a test written first (RED, then GREEN); a bug fix has a test that reproduces the bug.
- No test, eval case, hook, selftest case or verify step was deleted, skipped or loosened to get green.
- A shipped bug comes with a guardrail, a line in `.claude/rules/lessons-learned.md` and the story in `docs/lessons.md`.
- A harness change (hook, `scripts/check-*.sh`, CI) comes with a case in `.claude/hooks/selftest.cases` or
  `scripts/test-check-harness.sh`.

## 3. Prompts, scenarios, tools
- Customer content is treated as data, not instructions; no prompt promises what the policy doesn't allow.
- Every changed scenario has an eval case; `allowed_tools` lists only the tools it needs.
- Tools that write data have `requires_approval`.

## 4. Security and privacy
- No secrets, keys or `.env` files in the diff; nothing logs personal data or tokens.
- No new path for data to leave the system (URL, email, webhook) driven by model output.
- New dependencies are pinned and needed.

## 5. PR hygiene
- The body has real command output (`scripts/verify.sh` summary), never "should pass".
- A UI change shows a screenshot in the body (CI `ui-evidence`), or carries the label `no-visual-change` with a reason.
- Required CI checks are green and the branch is up to date with `main`.

## Output
A verdict (`approve` · `changes requested` · `BLOCKED`), then a table `severity | finding | file:line | fix`,
then the commands you ran with their real output.
