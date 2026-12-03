# ai-chatbot

<!-- Template CLAUDE.md: Claude Code loads this file at the start of every session. Keep it under ~200 lines.
     Write only what the agent CANNOT guess: exact commands, surprises, important files.
     Rules shared by every agent (Codex, Cursor, Claude) go in AGENTS.md, imported by the @ line at the end. -->

Customer-support chatbot: Python 3.12 + LiteLLM + open-source models (Ollama in dev, vLLM in production) + MCP.

## Commands
- Run the whole system: `docker compose up`
- Check before reporting done: `scripts/verify.sh` (lint + types + tests + quick eval)
- Test a single file: `pytest -q tests/test_router.py`
- Full eval (slow, ~5 minutes): `python evals/run.py`
- New scenario: `scripts/new-scenario.sh <name>` (generates both the scenario and its eval case; don't create them by hand)

## Map
- `bot/agent.py`: agent loop; `bot/router/`: intent classification; `bot/guardrails/`: input/output filters
- `bot/scenarios/*.yaml`: one file per situation, with `allowed_tools`
- `bot/mcp-servers/`: business tools (read: free; write: must have `requires_approval`)
- `evals/cases/`: bot behaviour evals
- Lessons: `.claude/rules/lessons-learned.md` (one line per rule, always loaded) · `docs/lessons.md` (the stories, read on demand)

## Surprises
- Ollama must be running on `localhost:11434` before tests that call the model.
- Ollama defaults to `num_ctx` = 2048 and silently truncates long prompts: always set `num_ctx` in `litellm/config.yaml`.
- `bot/knowledge/index/` is generated: don't edit it by hand, don't commit it.

## Long-running work
- At session start: read `docs/progress.md` (the SessionStart hook already prints its top).
- Work over 30 minutes: write a plan in `docs/plans/` first (template: `docs/plans/000-template.md`).
- At the end of each milestone: update `docs/progress.md`, run `scripts/verify.sh`.

## Subagents and /feature
`/feature` runs: `planner` → implement one task at a time (you or `implementer`; never two implementers in one
worktree) → `reviewer` (`docs/review-checklist.md`) → `qa-evidence`. Parallel work = separate branches/worktrees.

| Agent | Model | Writes? | Use for |
|---|---|---|---|
| `scout` | haiku | no | where is X, summarise a log |
| `planner` | opus | no | ordered task plan (you save it in `docs/plans/`) |
| `implementer` | opus | yes | one task, TDD, until `scripts/verify.sh` is green |
| `reviewer` | opus | no | branch diff vs `main` with the checklist, before the PR |
| `qa-evidence` | opus | evidence only | acceptance criteria → evidence, screenshots for the PR |

Output contract for every subagent: a verdict, issues as `file:line`, evidence (commands with real output). A decision
it can't make comes back as `BLOCKED: <question>`: answer it or ask the human; never let it guess.

## Harness
Hooks block or check automatically (`.claude/settings.json`); a block means change the approach, never work around it.
`scripts/check-harness.sh` checks the harness itself (model rules, context ≤ 20 KB, lessons format, CI); a hook change
adds a case to `.claude/hooks/selftest.cases`.

@AGENTS.md
