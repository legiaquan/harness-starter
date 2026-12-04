# AGENTS.md — shared rules for every coding agent

<!-- Template AGENTS.md: an open standard read by Claude Code (via @AGENTS.md in CLAUDE.md), Codex and Cursor.
     Every repeated agent mistake → add a line here, or better: a hook/test (see docs/lessons.md). -->

Precedence: this repo's rules (AGENTS.md, CLAUDE.md, `.claude/rules/`) win over skills from plugins; when they disagree, follow the repo and say so.

## Conventions
- Python 3.12, full type hints, clean `ruff` + `mypy`. No `# type: ignore` without a stated reason.
- Every MCP tool: strict JSON schema; errors return `{error, hint}` so the model knows what to do next.
- Prompts and scenarios are written in your customers' language; file and function names in English.
- New tests go in `tests/`, new evals in `evals/cases/`.

## Tool permissions
- **Allowed:** edit `bot/`, `tests/`, `evals/`, `docs/`; run `scripts/verify.sh`, `pytest`, `ruff`.
- **Ask first:** edit `litellm/config.yaml`, `bot/config.yaml`; add a dependency; change the DB schema; delete files.
- **Forbidden:** read `.env` or secret files, push straight to `main`, rewrite history (force push), call real customer APIs.

## Verification gates (not "done" until all are met)
- [ ] `scripts/verify.sh` is green; paste its last line into your report.
- [ ] Added/changed a scenario → a matching eval case exists in `evals/cases/`.
- [ ] Changed a prompt or the model → run the full `python evals/run.py`, record pass rate before/after.
- [ ] Fixed a mistake the agent caused → a guard against it, the story in `docs/lessons.md` and one rule line in
      `.claude/rules/lessons-learned.md` (`/fix-from-lesson`).

## Escalation
Blocked (missing permission, red test with no clear cause, conflicting requirements) → stop, write the blocker
in `docs/progress.md`, and report `BLOCKED: <question>` to whoever gave you the task (a human, or the agent that
dispatched you). Don't guess, don't disable tests to get green.

## Spec template when taking a task
Goal · Out of scope · Done criteria (a command you can run) · Files expected to change · Risks.
