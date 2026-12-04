# Harness Engineering — Template Library

[![template-test](https://github.com/legiaquan/harness-starter/actions/workflows/template-test.yml/badge.svg)](https://github.com/legiaquan/harness-starter/actions/workflows/template-test.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-3369ff.svg)](LICENSE)
[![Read the handbook](https://img.shields.io/badge/read-the%20handbook-3369ff.svg)](https://harness-engineering.camguide.app/)
[![GitHub stars](https://img.shields.io/github/stars/legiaquan/harness-starter?style=social)](https://github.com/legiaquan/harness-starter/stargazers)

**Same model, better results: a ready-made harness (rules, hooks, checks, CI) for coding agents such as Claude Code.**
**Cùng một model, kết quả tốt hơn: bộ harness dựng sẵn (luật, hook, kiểm tra, CI) cho coding agent như Claude Code.** ([Tiếng Việt ↓](#tiếng-việt))

<p align="center"><img src=".github/assets/harness-loop.svg" alt="The harness loop: you give a task, the harness builds context, the model decides, a PreToolUse hook checks the call, the tool runs, a PostToolUse hook lints, errors go back; the Stop hook lets the agent finish only when verify.sh is green" width="760"></p>

Every file here is a working template from the [Harness Engineering handbook](https://harness-engineering.camguide.app/),
where each one is explained in a lesson: why it exists, what mistake it prevents, and when you need it.
The example project is a Python customer-support chatbot (`ai-chatbot`); `scripts/init.sh` swaps in Node or Go.

## Quick start

1. **Use this template** (the green button above, or [this link](https://github.com/legiaquan/harness-starter/generate)), then clone your new repo.
   Or copy it into an existing repo: `git clone --depth 1 https://github.com/legiaquan/harness-starter.git && rm -rf harness-starter/.git`.
2. **Run `scripts/init.sh`**: pick your language (Python / Node / Go) and a safety level (safe / balanced / autonomous).
   It copies the matching `verify.sh` and `settings.json` into place, makes hooks executable and checks `jq` / `shellcheck`.
   ```console
   $ scripts/init.sh --lang node --safety balanced --yes
   Setting up the harness: language=node, safety=balanced
     scripts/verify.sh            <- variants/verify/node/verify.sh
     .claude/settings.json        <- variants/settings/balanced/settings.json
   ```
3. **Start Claude Code** in the folder (`claude`), run `/hooks` to see what loaded, and give it a task.
   Then edit `CLAUDE.md` and `AGENTS.md` so they describe *your* project, not the example.

Watch a real session first: [the first session](https://harness-engineering.camguide.app/00b-meet-the-agent/) and
[a hook blocking `rm -rf`](https://harness-engineering.camguide.app/02-guide-then-check/) (terminal recordings on the handbook).

## What's inside

Each row links to the file's part on the handbook's [harness structure](https://harness-engineering.camguide.app/harness-structure/) page and to the lesson that explains it.
Level: **beginner** = worth having from day one; **advanced** = add when you hit the problem it solves.

<!-- inside:start -->
| File | When to use it | Learn |
|---|---|---|
| [`CLAUDE.md`](CLAUDE.md)<br><sub>beginner</sub> | Day one: every repo that uses Claude Code. Replace the commands and surprises with your project's own. | [Part 1](https://harness-engineering.camguide.app/harness-structure/?part=1&tab=templates)<br>[Lesson 4](https://harness-engineering.camguide.app/04-context/) |
| [`AGENTS.md`](AGENTS.md)<br><sub>beginner</sub> | Day one, especially when the team uses several agents (Claude, Codex, Cursor). | [Part 2](https://harness-engineering.camguide.app/harness-structure/?part=2&tab=templates)<br>[Lesson 2](https://harness-engineering.camguide.app/02-guide-then-check/) |
| [`variants/settings/minimal/settings.json`](variants/settings/minimal/settings.json)<br><sub>beginner (level 1: basic)</sub> | Just starting out: block a few dangerous commands, one hook. Use it: `scripts/init.sh` does not pick this level; copy it to `.claude/settings.json`. | [Part 3](https://harness-engineering.camguide.app/harness-structure/?part=3&tab=templates)<br>[Lesson 7](https://harness-engineering.camguide.app/07-permissions-tools-sandbox/) |
| [`.claude/settings.json`](.claude/settings.json)<br><sub>beginner (level 2: full)</sub> | The starter kit default: allow/ask/deny + all 5 hooks. Use it once you have scripts/verify.sh. | [Part 3](https://harness-engineering.camguide.app/harness-structure/?part=3&tab=templates)<br>[Lesson 7](https://harness-engineering.camguide.app/07-permissions-tools-sandbox/) |
| [`variants/settings/safe/settings.json`](variants/settings/safe/settings.json)<br><sub>advanced (level 3: strict)</sub> | Repos with real data or agents running unattended: ask before any git/python, block the network. Use it: `scripts/init.sh --safety safe`. | [Part 3](https://harness-engineering.camguide.app/harness-structure/?part=3&tab=templates)<br>[Lesson 7](https://harness-engineering.camguide.app/07-permissions-tools-sandbox/) |
| [`variants/settings/local/settings.local.json`](variants/settings/local/settings.local.json)<br><sub>beginner</sub> | Permissions just for your machine (docker, ollama). Use it: copy to `.claude/settings.local.json` (already in `.gitignore`), never commit it. | [Part 4](https://harness-engineering.camguide.app/harness-structure/?part=4&tab=templates)<br>[Lesson 7](https://harness-engineering.camguide.app/07-permissions-tools-sandbox/) |
| [`.claude/rules/mcp-servers.md`](.claude/rules/mcp-servers.md)<br><sub>advanced</sub> | When the bot has its own MCP tools: rules load only when the agent edits bot/mcp-servers/. | [Part 5](https://harness-engineering.camguide.app/harness-structure/?part=5&tab=templates)<br>[Lesson 4](https://harness-engineering.camguide.app/04-context/) |
| [`.claude/rules/prompts.md`](.claude/rules/prompts.md)<br><sub>advanced</sub> | When you start editing prompts/scenarios regularly. | [Part 5](https://harness-engineering.camguide.app/harness-structure/?part=5&tab=templates)<br>[Lesson 4](https://harness-engineering.camguide.app/04-context/) |
| [`.claude/rules/tests.md`](.claude/rules/tests.md)<br><sub>beginner</sub> | When the agent has "fixed the test to make it green" instead of fixing the code. | [Part 5](https://harness-engineering.camguide.app/harness-structure/?part=5&tab=templates)<br>[Lesson 4](https://harness-engineering.camguide.app/04-context/) |
| [`.claude/rules/lessons-learned.md`](.claude/rules/lessons-learned.md)<br><sub>beginner</sub> | From the first mistake: one short line per rule learned, with what enforces it (automated: hook\|selftest\|test\|ci\|no). Always loaded, so keep it small; the story goes in docs/lessons.md. | [Part 13](https://harness-engineering.camguide.app/harness-structure/?part=13&tab=templates)<br>[Lesson 3](https://harness-engineering.camguide.app/03-ratchet/) |
| [`.claude/hooks/session-start.sh`](.claude/hooks/session-start.sh)<br><sub>beginner</sub> | Work that spans many sessions: every new session reads docs/progress.md automatically. | [Part 6](https://harness-engineering.camguide.app/harness-structure/?part=6&tab=templates)<br>[Lesson 2](https://harness-engineering.camguide.app/02-guide-then-check/) |
| [`.claude/hooks/block-dangerous.sh`](.claude/hooks/block-dangerous.sh)<br><sub>beginner</sub> | The first hook to add: blocks recursive deletes, force pushes, reading .env. | [Part 6](https://harness-engineering.camguide.app/harness-structure/?part=6&tab=templates)<br>[Lesson 2](https://harness-engineering.camguide.app/02-guide-then-check/) |
| [`.claude/hooks/protect-files.sh`](.claude/hooks/protect-files.sh)<br><sub>beginner</sub> | Repos with secret files or generated files the agent must not edit by hand. | [Part 6](https://harness-engineering.camguide.app/harness-structure/?part=6&tab=templates)<br>[Lesson 2](https://harness-engineering.camguide.app/02-guide-then-check/) |
| [`.claude/hooks/lint-on-edit.sh`](.claude/hooks/lint-on-edit.sh)<br><sub>beginner</sub> | When the agent keeps leaving lint/format errors: check right after every file edit. | [Part 6](https://harness-engineering.camguide.app/harness-structure/?part=6&tab=templates)<br>[Lesson 2](https://harness-engineering.camguide.app/02-guide-then-check/) |
| [`.claude/hooks/stop-gate.sh`](.claude/hooks/stop-gate.sh)<br><sub>advanced</sub> | When the agent says "done" while tests are red. Needs scripts/verify.sh --quick to run in under ~1 minute. | [Part 6](https://harness-engineering.camguide.app/harness-structure/?part=6&tab=templates)<br>[Lesson 2](https://harness-engineering.camguide.app/02-guide-then-check/) |
| [`.claude/hooks/lib/require-jq.sh`](.claude/hooks/lib/require-jq.sh)<br><sub>advanced</sub> | Sourced by every hook that reads JSON with jq: without jq the hook blocks (fails closed) instead of letting everything through. | [Part 6](https://harness-engineering.camguide.app/harness-structure/?part=6&tab=templates)<br>[Lesson 2](https://harness-engineering.camguide.app/02-guide-then-check/) |
| [`.claude/hooks/lib/shell-words.sh`](.claude/hooks/lib/shell-words.sh)<br><sub>advanced</sub> | Sourced by block-dangerous.sh: reads a command the way the shell does (quotes, backslashes, braces, ; \| && segments), so quoting can't hide a secret file name. | [Part 6](https://harness-engineering.camguide.app/harness-structure/?part=6&tab=templates)<br>[Lesson 2](https://harness-engineering.camguide.app/02-guide-then-check/) |
| [`.claude/hooks/selftest.sh`](.claude/hooks/selftest.sh)<br><sub>advanced</sub> | As soon as you have more than one hook: runs every case in selftest.cases with fake input, locally and in CI. | [Part 6](https://harness-engineering.camguide.app/harness-structure/?part=6&tab=templates)<br>[Lesson 2](https://harness-engineering.camguide.app/02-guide-then-check/) |
| [`.claude/hooks/selftest.cases`](.claude/hooks/selftest.cases)<br><sub>advanced</sub> | Every hook change adds a blocked case and a safe look-alike here, so a broken guard can't merge. | [Part 6](https://harness-engineering.camguide.app/harness-structure/?part=6&tab=templates)<br>[Lesson 2](https://harness-engineering.camguide.app/02-guide-then-check/) |
| [`scripts/test-stop-gate.sh`](scripts/test-stop-gate.sh)<br><sub>advanced</sub> | Several agents or worktrees on one repo: proves the stop gate looks only at this branch's changes and handles paths with spaces. | [Part 6](https://harness-engineering.camguide.app/harness-structure/?part=6&tab=templates)<br>[Lesson 2](https://harness-engineering.camguide.app/02-guide-then-check/) |
| [`.claude/skills/add-scenario/SKILL.md`](.claude/skills/add-scenario/SKILL.md)<br><sub>advanced</sub> | The second time you add a scenario: package the procedure so you never have to explain it again. | [Part 7](https://harness-engineering.camguide.app/harness-structure/?part=7&tab=templates)<br>[Lesson 4](https://harness-engineering.camguide.app/04-context/) |
| [`.claude/skills/add-mcp-tool/SKILL.md`](.claude/skills/add-mcp-tool/SKILL.md)<br><sub>advanced</sub> | When the bot starts to have many business tools. | [Part 7](https://harness-engineering.camguide.app/harness-structure/?part=7&tab=templates)<br>[Lesson 4](https://harness-engineering.camguide.app/04-context/) |
| [`.claude/skills/run-evals/SKILL.md`](.claude/skills/run-evals/SKILL.md)<br><sub>advanced</sub> | Once you have evals/ and need a fair before/after comparison. | [Part 7](https://harness-engineering.camguide.app/harness-structure/?part=7&tab=templates)<br>[Lesson 4](https://harness-engineering.camguide.app/04-context/) |
| [`.claude/skills/fix-from-lesson/SKILL.md`](.claude/skills/fix-from-lesson/SKILL.md)<br><sub>beginner</sub> | Every time you fix an agent or bot mistake: go round the full ratchet loop and log it. | [Part 7](https://harness-engineering.camguide.app/harness-structure/?part=7&tab=templates)<br>[Lesson 4](https://harness-engineering.camguide.app/04-context/) |
| [`.claude/skills/feature/SKILL.md`](.claude/skills/feature/SKILL.md)<br><sub>advanced</sub> | Changes that span several files: planner → one task at a time → reviewer → qa-evidence, in one branch and one worktree. | [Part 7](https://harness-engineering.camguide.app/harness-structure/?part=7&tab=templates)<br>[Lesson 4](https://harness-engineering.camguide.app/04-context/) |
| [`.claude/agents/planner.md`](.claude/agents/planner.md)<br><sub>advanced</sub> | Work over 30 minutes or touching many directories: a read-only plan before coding (you save it in docs/plans/). | [Part 8](https://harness-engineering.camguide.app/harness-structure/?part=8&tab=templates)<br>[Lesson 5](https://harness-engineering.camguide.app/05-multi-agent/) |
| [`.claude/agents/implementer.md`](.claude/agents/implementer.md)<br><sub>advanced</sub> | Pairs with planner: does one task at a time with TDD on a strong model; never two implementers in one worktree. | [Part 8](https://harness-engineering.camguide.app/harness-structure/?part=8&tab=templates)<br>[Lesson 5](https://harness-engineering.camguide.app/05-multi-agent/) |
| [`.claude/agents/reviewer.md`](.claude/agents/reviewer.md)<br><sub>advanced</sub> | Before every PR: a read-only review of the branch diff with docs/review-checklist.md, on a strong model. | [Part 8](https://harness-engineering.camguide.app/harness-structure/?part=8&tab=templates)<br>[Lesson 5](https://harness-engineering.camguide.app/05-multi-agent/) |
| [`.claude/agents/qa-evidence.md`](.claude/agents/qa-evidence.md)<br><sub>advanced</sub> | The last step of /feature: maps each acceptance criterion to real evidence and screenshots for the PR body. | [Part 8](https://harness-engineering.camguide.app/harness-structure/?part=8&tab=templates)<br>[Lesson 5](https://harness-engineering.camguide.app/05-multi-agent/) |
| [`docs/review-checklist.md`](docs/review-checklist.md)<br><sub>advanced</sub> | One checklist for the reviewer subagent and for humans on the PR, so both check the same things. | [Part 8](https://harness-engineering.camguide.app/harness-structure/?part=8&tab=templates)<br>[Lesson 5](https://harness-engineering.camguide.app/05-multi-agent/) |
| [`.claude/agents/prompt-reviewer.md`](.claude/agents/prompt-reviewer.md)<br><sub>advanced</sub> | Before merging a prompt/scenario change. | [Part 8](https://harness-engineering.camguide.app/harness-structure/?part=8&tab=templates)<br>[Lesson 5](https://harness-engineering.camguide.app/05-multi-agent/) |
| [`.claude/agents/security-reviewer.md`](.claude/agents/security-reviewer.md)<br><sub>advanced</sub> | Before merging a tool that writes data, a guardrail or a new dependency. | [Part 8](https://harness-engineering.camguide.app/harness-structure/?part=8&tab=templates)<br>[Lesson 5](https://harness-engineering.camguide.app/05-multi-agent/) |
| [`.claude/agents/eval-runner.md`](.claude/agents/eval-runner.md)<br><sub>advanced</sub> | When eval logs are too long for the main agent's context. | [Part 8](https://harness-engineering.camguide.app/harness-structure/?part=8&tab=templates)<br>[Lesson 5](https://harness-engineering.camguide.app/05-multi-agent/) |
| [`.claude/agents/scout.md`](.claude/agents/scout.md)<br><sub>beginner</sub> | Look up "where is X" with a cheap model and keep the main agent's context lean. | [Part 8](https://harness-engineering.camguide.app/harness-structure/?part=8&tab=templates)<br>[Lesson 5](https://harness-engineering.camguide.app/05-multi-agent/) |
| [`.mcp.json`](.mcp.json)<br><sub>advanced</sub> | When the agent needs sample data (Postgres, read-only user). Set DEV_DATABASE_URL in the environment, never in the file. A server only one subagent needs goes in that agent's mcpServers. | [Part 9](https://harness-engineering.camguide.app/harness-structure/?part=9&tab=templates)<br>[Lesson 7](https://harness-engineering.camguide.app/07-permissions-tools-sandbox/) |
| [`scripts/verify.sh`](scripts/verify.sh)<br><sub>beginner</sub> | Day one: one command that defines "done" for hooks, CI and humans. | [Part 10](https://harness-engineering.camguide.app/harness-structure/?part=10&tab=templates)<br>[Lesson 2](https://harness-engineering.camguide.app/02-guide-then-check/) |
| [`scripts/check-harness.sh`](scripts/check-harness.sh)<br><sub>advanced</sub> | Once the harness has hooks and agents: checks the harness itself (model rules, context ≤ 20 KB, lessons format, secrets, CI parity). | [Part 10](https://harness-engineering.camguide.app/harness-structure/?part=10&tab=templates)<br>[Lesson 2](https://harness-engineering.camguide.app/02-guide-then-check/) |
| [`scripts/test-check-harness.sh`](scripts/test-check-harness.sh)<br><sub>advanced</sub> | Pairs with check-harness.sh: breaks one rule at a time in a copy and expects a failure, so no check can be weakened silently. | [Part 10](https://harness-engineering.camguide.app/harness-structure/?part=10&tab=templates)<br>[Lesson 2](https://harness-engineering.camguide.app/02-guide-then-check/) |
| [`docs/plans/000-template.md`](docs/plans/000-template.md)<br><sub>advanced</sub> | Multi-session work: copy to 001-<name>.md; every milestone has a runnable "Done when". | [Part 11](https://harness-engineering.camguide.app/harness-structure/?part=11&tab=templates)<br>[Lesson 5](https://harness-engineering.camguide.app/05-multi-agent/) |
| [`docs/progress.md`](docs/progress.md)<br><sub>beginner</sub> | Multi-session work: record what's in progress, the next step, blockers. | [Part 12](https://harness-engineering.camguide.app/harness-structure/?part=12&tab=templates)<br>[Lesson 4](https://harness-engineering.camguide.app/04-context/) |
| [`docs/lessons.md`](docs/lessons.md)<br><sub>beginner</sub> | From the first mistake: the full story of each mistake and its guard. Not loaded every session; the one-line rule goes in .claude/rules/lessons-learned.md. | [Part 13](https://harness-engineering.camguide.app/harness-structure/?part=13&tab=templates)<br>[Lesson 3](https://harness-engineering.camguide.app/03-ratchet/) |
| [`evals/cases/refund-policy.yaml`](evals/cases/refund-policy.yaml)<br><sub>advanced</sub> | Once the bot can chat: every real mistake becomes a case, rerun on every prompt/model change. | [Part 14](https://harness-engineering.camguide.app/harness-structure/?part=14&tab=templates)<br>[Lesson 10](https://harness-engineering.camguide.app/10-evals-in-depth/) |
| [`.github/workflows/ci.yml`](.github/workflows/ci.yml)<br><sub>beginner</sub> | As soon as you have verify.sh: local hooks can be switched off, CI can't. | [Part 15](https://harness-engineering.camguide.app/harness-structure/?part=15&tab=templates)<br>[Lesson 3](https://harness-engineering.camguide.app/03-ratchet/) |
| [`.github/workflows/ui-evidence.yml`](.github/workflows/ui-evidence.yml)<br><sub>advanced</sub> | Projects with a UI: a PR that touches UI files must show a screenshot, or carry the label no-visual-change. | [Part 15](https://harness-engineering.camguide.app/harness-structure/?part=15&tab=templates)<br>[Lesson 3](https://harness-engineering.camguide.app/03-ratchet/) |
| [`scripts/check-ui-evidence.sh`](scripts/check-ui-evidence.sh)<br><sub>advanced</sub> | Used by ui-evidence.yml: set UI_GLOBS to your UI paths. | [Part 15](https://harness-engineering.camguide.app/harness-structure/?part=15&tab=templates)<br>[Lesson 3](https://harness-engineering.camguide.app/03-ratchet/) |
| [`scripts/test-check-ui-evidence.sh`](scripts/test-check-ui-evidence.sh)<br><sub>advanced</sub> | Pairs with check-ui-evidence.sh: fake file lists, PR bodies and labels with the expected result. | [Part 15](https://harness-engineering.camguide.app/harness-structure/?part=15&tab=templates)<br>[Lesson 3](https://harness-engineering.camguide.app/03-ratchet/) |
| [`.github/required-checks.txt`](.github/required-checks.txt)<br><sub>advanced</sub> | When main has branch protection: the job names it requires; check-harness.sh fails if a job is renamed without updating it. | [Part 15](https://harness-engineering.camguide.app/harness-structure/?part=15&tab=templates)<br>[Lesson 3](https://harness-engineering.camguide.app/03-ratchet/) |
| [`.devcontainer/devcontainer.json`](.devcontainer/devcontainer.json)<br><sub>advanced</sub> | When the agent runs unattended for long or with permission prompts bypassed: run it in a container. | [Part 16](https://harness-engineering.camguide.app/harness-structure/?part=16&tab=templates)<br>[Lesson 7](https://harness-engineering.camguide.app/07-permissions-tools-sandbox/) |
| [`orchestrator/README.md`](orchestrator/README.md)<br><sub>advanced</sub> | Teams where coordinator bots dispatch work to worker agents and a review bot gates the merge: what the orchestrator profile adds and how to apply it. | [Part 2](https://harness-engineering.camguide.app/harness-structure/?part=2&tab=templates)<br>[Lesson 2](https://harness-engineering.camguide.app/02-guide-then-check/) |
| [`orchestrator/apply.sh`](orchestrator/apply.sh)<br><sub>advanced</sub> | Adds the orchestrator profile on top of the standalone harness (hook, settings, selftest cases, AGENTS.md block). Idempotent: a second run changes nothing. | [Part 2](https://harness-engineering.camguide.app/harness-structure/?part=2&tab=templates)<br>[Lesson 2](https://harness-engineering.camguide.app/02-guide-then-check/) |
| [`orchestrator/AGENTS.orchestrator.md`](orchestrator/AGENTS.orchestrator.md)<br><sub>advanced</sub> | The worker contract apply.sh puts into AGENTS.md: BLOCKED back to the dispatching bot, done = harness gate, branch protection is the merge gate. | [Part 2](https://harness-engineering.camguide.app/harness-structure/?part=2&tab=templates)<br>[Lesson 2](https://harness-engineering.camguide.app/02-guide-then-check/) |
| [`orchestrator/.claude/hooks/gh-comment-guard.sh`](orchestrator/.claude/hooks/gh-comment-guard.sh)<br><sub>advanced</sub> | Several bots post on the same repo: every PR title, comment and review must start with the author's bot prefix (configurable list). | [Part 6](https://harness-engineering.camguide.app/harness-structure/?part=6&tab=templates)<br>[Lesson 2](https://harness-engineering.camguide.app/02-guide-then-check/) |
| [`orchestrator/.claude/hooks/lib/gh_comment_guard.py`](orchestrator/.claude/hooks/lib/gh_comment_guard.py)<br><sub>advanced</sub> | Used by gh-comment-guard.sh: reads gh pr/issue/api commands like the shell does (needs python3; without it the guard blocks). | [Part 6](https://harness-engineering.camguide.app/harness-structure/?part=6&tab=templates)<br>[Lesson 2](https://harness-engineering.camguide.app/02-guide-then-check/) |
| [`orchestrator/.claude/hooks/selftest.orchestrator.cases`](orchestrator/.claude/hooks/selftest.orchestrator.cases)<br><sub>advanced</sub> | The guard's 90 selftest cases; apply.sh merges them into .claude/hooks/selftest.cases with your first prefix. | [Part 6](https://harness-engineering.camguide.app/harness-structure/?part=6&tab=templates)<br>[Lesson 2](https://harness-engineering.camguide.app/02-guide-then-check/) |
| [`orchestrator/.claude/hooks/fixtures/gh-api-no-prefix.json`](orchestrator/.claude/hooks/fixtures/gh-api-no-prefix.json)<br><sub>advanced</sub> | Fixture for a gh-comment-guard selftest case (a body, review or GraphQL query read from a file). | [Part 6](https://harness-engineering.camguide.app/harness-structure/?part=6&tab=templates)<br>[Lesson 2](https://harness-engineering.camguide.app/02-guide-then-check/) |
| [`orchestrator/.claude/hooks/fixtures/gh-api-ok.json`](orchestrator/.claude/hooks/fixtures/gh-api-ok.json)<br><sub>advanced</sub> | Fixture for a gh-comment-guard selftest case (a body, review or GraphQL query read from a file). | [Part 6](https://harness-engineering.camguide.app/harness-structure/?part=6&tab=templates)<br>[Lesson 2](https://harness-engineering.camguide.app/02-guide-then-check/) |
| [`orchestrator/.claude/hooks/fixtures/gh-body-no-prefix.md`](orchestrator/.claude/hooks/fixtures/gh-body-no-prefix.md)<br><sub>advanced</sub> | Fixture for a gh-comment-guard selftest case (a body, review or GraphQL query read from a file). | [Part 6](https://harness-engineering.camguide.app/harness-structure/?part=6&tab=templates)<br>[Lesson 2](https://harness-engineering.camguide.app/02-guide-then-check/) |
| [`orchestrator/.claude/hooks/fixtures/gh-body-ok.md`](orchestrator/.claude/hooks/fixtures/gh-body-ok.md)<br><sub>advanced</sub> | Fixture for a gh-comment-guard selftest case (a body, review or GraphQL query read from a file). | [Part 6](https://harness-engineering.camguide.app/harness-structure/?part=6&tab=templates)<br>[Lesson 2](https://harness-engineering.camguide.app/02-guide-then-check/) |
| [`orchestrator/.claude/hooks/fixtures/gh-graphql-addcomment.graphql`](orchestrator/.claude/hooks/fixtures/gh-graphql-addcomment.graphql)<br><sub>advanced</sub> | Fixture for a gh-comment-guard selftest case (a body, review or GraphQL query read from a file). | [Part 6](https://harness-engineering.camguide.app/harness-structure/?part=6&tab=templates)<br>[Lesson 2](https://harness-engineering.camguide.app/02-guide-then-check/) |
| [`orchestrator/.claude/hooks/fixtures/gh-graphql-addcomment.json`](orchestrator/.claude/hooks/fixtures/gh-graphql-addcomment.json)<br><sub>advanced</sub> | Fixture for a gh-comment-guard selftest case (a body, review or GraphQL query read from a file). | [Part 6](https://harness-engineering.camguide.app/harness-structure/?part=6&tab=templates)<br>[Lesson 2](https://harness-engineering.camguide.app/02-guide-then-check/) |
| [`orchestrator/.claude/hooks/fixtures/gh-graphql-query.graphql`](orchestrator/.claude/hooks/fixtures/gh-graphql-query.graphql)<br><sub>advanced</sub> | Fixture for a gh-comment-guard selftest case (a body, review or GraphQL query read from a file). | [Part 6](https://harness-engineering.camguide.app/harness-structure/?part=6&tab=templates)<br>[Lesson 2](https://harness-engineering.camguide.app/02-guide-then-check/) |
| [`.claude/hooks/lib/hits.sh`](.claude/hooks/lib/hits.sh)<br><sub>advanced</sub> | Sourced by the blocking hooks: one line per block in .claude/logs/hook-hits.jsonl (hook, rule, time; never the command). | [Part 6](https://harness-engineering.camguide.app/harness-structure/?part=6&tab=templates)<br>[Lesson 2](https://harness-engineering.camguide.app/02-guide-then-check/) |
| [`scripts/harness-health.sh`](scripts/harness-health.sh)<br><sub>advanced</sub> | The harness's numbers as JSON (context bytes, selftest cases, lessons automated, CI parity, hook hits) for a scorecard or a team dashboard. | [Part 10](https://harness-engineering.camguide.app/harness-structure/?part=10&tab=templates)<br>[Lesson 2](https://harness-engineering.camguide.app/02-guide-then-check/) |
| [`.claude/harness.json`](.claude/harness.json)<br><sub>advanced</sub> | Records the starter version, profile and customizations this harness was built from, so an upgrade is a list of changes. | [Part 10](https://harness-engineering.camguide.app/harness-structure/?part=10&tab=templates)<br>[Lesson 2](https://harness-engineering.camguide.app/02-guide-then-check/) |
| [`.claude/skills/new-agent/SKILL.md`](.claude/skills/new-agent/SKILL.md)<br><sub>advanced</sub> | Adding a subagent later: walks the tool decision tree (write? docs? LSP? browser? data? web? preload? lookup?), then check-harness. | [Part 7](https://harness-engineering.camguide.app/harness-structure/?part=7&tab=templates)<br>[Lesson 4](https://harness-engineering.camguide.app/04-context/) |
| [`orchestrator/scripts/check-pr-contract.sh`](orchestrator/scripts/check-pr-contract.sh)<br><sub>advanced</sub> | The orchestrator profile's measurement contract in CI: PR title starts with a bot prefix, every commit has a Co-Authored-By: Claude trailer. | [Part 15](https://harness-engineering.camguide.app/harness-structure/?part=15&tab=templates)<br>[Lesson 3](https://harness-engineering.camguide.app/03-ratchet/) |
| [`orchestrator/.github/workflows/pr-contract.yml`](orchestrator/.github/workflows/pr-contract.yml)<br><sub>advanced</sub> | Runs check-pr-contract.sh on every PR (copied by orchestrator/apply.sh). | [Part 15](https://harness-engineering.camguide.app/harness-structure/?part=15&tab=templates)<br>[Lesson 3](https://harness-engineering.camguide.app/03-ratchet/) |
| [`addons/graphify/README.md`](addons/graphify/README.md)<br><sub>advanced</sub> | Optional code knowledge graph: when it is worth it, what it costs, and how it fits the harness without growing CLAUDE.md. | [Part 5](https://harness-engineering.camguide.app/harness-structure/?part=5&tab=templates)<br>[Lesson 4](https://harness-engineering.camguide.app/04-context/) |
| [`addons/graphify/apply.sh`](addons/graphify/apply.sh)<br><sub>advanced</sub> | After graphify's own install: moves its sections into rule files, guards its hooks, gitignores graphify-out/. Idempotent. | [Part 5](https://harness-engineering.camguide.app/harness-structure/?part=5&tab=templates)<br>[Lesson 4](https://harness-engineering.camguide.app/04-context/) |
| [`addons/graphify/.claude/rules/graphify.md`](addons/graphify/.claude/rules/graphify.md)<br><sub>advanced</sub> | graphify's rules for Claude, scoped to code files and counted in the context budget. | [Part 5](https://harness-engineering.camguide.app/harness-structure/?part=5&tab=templates)<br>[Lesson 4](https://harness-engineering.camguide.app/04-context/) |
| [`addons/graphify/.agents/rules/graphify.md`](addons/graphify/.agents/rules/graphify.md)<br><sub>advanced</sub> | graphify's rules for Antigravity (.agents/), the same content. | [Part 5](https://harness-engineering.camguide.app/harness-structure/?part=5&tab=templates)<br>[Lesson 4](https://harness-engineering.camguide.app/04-context/) |
| [`addons/graphify/.claude/hooks/graphify-guard.sh`](addons/graphify/.claude/hooks/graphify-guard.sh)<br><sub>advanced</sub> | Wraps graphify hook-guard: does nothing where graphify is missing, never --strict. | [Part 6](https://harness-engineering.camguide.app/harness-structure/?part=6&tab=templates)<br>[Lesson 2](https://harness-engineering.camguide.app/02-guide-then-check/) |
| [`addons/graphify/graphify.cases`](addons/graphify/graphify.cases)<br><sub>advanced</sub> | The guard's selftest cases (graphify missing: exit 0); apply.sh merges them. | [Part 6](https://harness-engineering.camguide.app/harness-structure/?part=6&tab=templates)<br>[Lesson 2](https://harness-engineering.camguide.app/02-guide-then-check/) |
| [`addons/graphify/graphify-hooks.json`](addons/graphify/graphify-hooks.json)<br><sub>advanced</sub> | The guarded hook entries apply.sh puts in .claude/settings.json in place of the raw ones. | [Part 6](https://harness-engineering.camguide.app/harness-structure/?part=6&tab=templates)<br>[Lesson 2](https://harness-engineering.camguide.app/02-guide-then-check/) |
| [`addons/graphify/.graphifyignore`](addons/graphify/.graphifyignore)<br><sub>advanced</sub> | What graphify must never read or send to a model: secrets, keystores, large images and build output. | [Part 5](https://harness-engineering.camguide.app/harness-structure/?part=5&tab=templates)<br>[Lesson 4](https://harness-engineering.camguide.app/04-context/) |
| [`orchestrator/bot-team/README.md`](orchestrator/bot-team/README.md)<br><sub>advanced</sub> | A team of long-lived bots (lead, app, backend, review) above the repo harness: the 7-part standard the bot-setup skill audits. | [Part 8](https://harness-engineering.camguide.app/harness-structure/?part=8&tab=templates)<br>[Lesson 5](https://harness-engineering.camguide.app/05-multi-agent/) |
| [`orchestrator/bot-team/souls/lead.md`](orchestrator/bot-team/souls/lead.md)<br><sub>advanced</sub> | The lead bot's SOUL: plans and routes work, writes no code, decides technical questions, never merges. | [Part 8](https://harness-engineering.camguide.app/harness-structure/?part=8&tab=templates)<br>[Lesson 5](https://harness-engineering.camguide.app/05-multi-agent/) |
| [`orchestrator/bot-team/souls/app.md`](orchestrator/bot-team/souls/app.md)<br><sub>advanced</sub> | The app bot's SOUL: UI work through workers (worker-spec), waits for the API contract, never merges. | [Part 8](https://harness-engineering.camguide.app/harness-structure/?part=8&tab=templates)<br>[Lesson 5](https://harness-engineering.camguide.app/05-multi-agent/) |
| [`orchestrator/bot-team/souls/backend.md`](orchestrator/bot-team/souls/backend.md)<br><sub>advanced</sub> | The backend bot's SOUL: API, database, infrastructure and deploys (deploy skill), never merges. | [Part 8](https://harness-engineering.camguide.app/harness-structure/?part=8&tab=templates)<br>[Lesson 5](https://harness-engineering.camguide.app/05-multi-agent/) |
| [`orchestrator/bot-team/souls/review.md`](orchestrator/bot-team/souls/review.md)<br><sub>advanced</sub> | The review bot's SOUL: reviews every PR in scope, sets the required review status, the only bot that merges. | [Part 8](https://harness-engineering.camguide.app/harness-structure/?part=8&tab=templates)<br>[Lesson 5](https://harness-engineering.camguide.app/05-multi-agent/) |
| [`orchestrator/bot-team/skills/worker-spec/SKILL.md`](orchestrator/bot-team/skills/worker-spec/SKILL.md)<br><sub>advanced</sub> | Every hand-off to a coding worker: an explicit model, checked when the worker starts, the harness gate, screenshots, prefix, trailer, report format. | [Part 7](https://harness-engineering.camguide.app/harness-structure/?part=7&tab=templates)<br>[Lesson 4](https://harness-engineering.camguide.app/04-context/) |
| [`orchestrator/bot-team/skills/pr-review/SKILL.md`](orchestrator/bot-team/skills/pr-review/SKILL.md)<br><sub>advanced</sub> | The review bot's procedure: shared checklist, real runs on the head SHA, verdict, status check on that SHA, merge rules. | [Part 7](https://harness-engineering.camguide.app/harness-structure/?part=7&tab=templates)<br>[Lesson 4](https://harness-engineering.camguide.app/04-context/) |
| [`orchestrator/bot-team/skills/deploy/SKILL.md`](orchestrator/bot-team/skills/deploy/SKILL.md)<br><sub>advanced</sub> | Deploy and roll back: production only after main is green, migrations first with a backup, secrets only in the platform's store. | [Part 7](https://harness-engineering.camguide.app/harness-structure/?part=7&tab=templates)<br>[Lesson 4](https://harness-engineering.camguide.app/04-context/) |
| [`orchestrator/bot-team/skills/worktree-cleanup/SKILL.md`](orchestrator/bot-team/skills/worktree-cleanup/SKILL.md)<br><sub>advanced</sub> | Remove finished worker worktrees and fast-forward each main checkout; run by the PR-merged automation. | [Part 7](https://harness-engineering.camguide.app/harness-structure/?part=7&tab=templates)<br>[Lesson 4](https://harness-engineering.camguide.app/04-context/) |
| [`orchestrator/bot-team/skills/worktree-cleanup/cleanup.py`](orchestrator/bot-team/skills/worktree-cleanup/cleanup.py)<br><sub>advanced</sub> | Used by worktree-cleanup: removes a worktree only when its PR is merged or closed, it is clean and nothing is unpushed. | [Part 7](https://harness-engineering.camguide.app/harness-structure/?part=7&tab=templates)<br>[Lesson 4](https://harness-engineering.camguide.app/04-context/) |
| [`orchestrator/bot-team/guards/global-guard.sh`](orchestrator/bot-team/guards/global-guard.sh)<br><sub>advanced</sub> | One guard for every bot and worker (Bash + infrastructure MCP): blocks what cannot be undone, fails closed, logs hits without command text. | [Part 6](https://harness-engineering.camguide.app/harness-structure/?part=6&tab=templates)<br>[Lesson 2](https://harness-engineering.camguide.app/02-guide-then-check/) |
| [`orchestrator/bot-team/guards/mcp-check.pl`](orchestrator/bot-team/guards/mcp-check.pl)<br><sub>advanced</sub> | Used by global-guard.sh: finds destructive calls in an infrastructure MCP input (DELETE on services, SQL DROP/TRUNCATE). | [Part 6](https://harness-engineering.camguide.app/harness-structure/?part=6&tab=templates)<br>[Lesson 2](https://harness-engineering.camguide.app/02-guide-then-check/) |
| [`orchestrator/bot-team/guards/bash-check.pl`](orchestrator/bot-team/guards/bash-check.pl)<br><sub>advanced</sub> | Used by global-guard.sh: the Bash rules (repo delete, gh api DELETE and protection writes, force push or deleting main, wrangler deletes, destructive SQL, rm -rf on / or home), after quoting, variables and message flags are resolved. | [Part 6](https://harness-engineering.camguide.app/harness-structure/?part=6&tab=templates)<br>[Lesson 2](https://harness-engineering.camguide.app/02-guide-then-check/) |
| [`orchestrator/bot-team/guards/guard.conf.example`](orchestrator/bot-team/guards/guard.conf.example)<br><sub>advanced</sub> | The team's private settings for the guard (review bot home, coordinator CLI, log dir): copy to guard.conf; the guard blocks everything while a placeholder is left. | [Part 6](https://harness-engineering.camguide.app/harness-structure/?part=6&tab=templates)<br>[Lesson 2](https://harness-engineering.camguide.app/02-guide-then-check/) |
| [`orchestrator/bot-team/guards/selftest.sh`](orchestrator/bot-team/guards/selftest.sh)<br><sub>advanced</sub> | 212 block/allow cases for the shared guard; run it after every guard change. | [Part 6](https://harness-engineering.camguide.app/harness-structure/?part=6&tab=templates)<br>[Lesson 2](https://harness-engineering.camguide.app/02-guide-then-check/) |
| [`orchestrator/bot-team/profile-settings.json`](orchestrator/bot-team/profile-settings.json)<br><sub>advanced</sub> | What the team's Claude profile settings.json needs: the shared guard on Bash and infrastructure MCP, conflicting plugins and claude.ai connectors off. | [Part 3](https://harness-engineering.camguide.app/harness-structure/?part=3&tab=templates)<br>[Lesson 7](https://harness-engineering.camguide.app/07-permissions-tools-sandbox/) |
| [`orchestrator/bot-team/automations.json`](orchestrator/bot-team/automations.json)<br><sub>advanced</sub> | The 6 team automations: auto-review, CI failure report, worktree cleanup, dashboard, weekly report, monthly rule pruning. | [Part 15](https://harness-engineering.camguide.app/harness-structure/?part=15&tab=templates)<br>[Lesson 3](https://harness-engineering.camguide.app/03-ratchet/) |
| [`orchestrator/bot-team/dashboard.example.json`](orchestrator/bot-team/dashboard.example.json)<br><sub>advanced</sub> | The data behind the team dashboard: audit score, weekly metrics, harness per repo. | [Part 14](https://harness-engineering.camguide.app/harness-structure/?part=14&tab=templates)<br>[Lesson 10](https://harness-engineering.camguide.app/10-evals-in-depth/) |
<!-- inside:end -->

Also in the repo: `scripts/init.sh` (setup), `variants/` (see below), `README.md`, `LICENSE`, `CONTRIBUTING.md`,
`CODE_OF_CONDUCT.md`, `SECURITY.md`, `CHANGELOG.md`, and `.github/` (issue forms, PR template, CI for this repo).

## Choose a variant

The root holds the default: **Python + balanced**. Everything else lives in [`variants/`](variants/), described in [VARIANTS.md](VARIANTS.md).

| You want | Run | Or copy by hand |
|---|---|---|
| Node.js / TypeScript | `scripts/init.sh --lang node` | `variants/verify/node/verify.sh` → `scripts/verify.sh` |
| Go | `scripts/init.sh --lang go` | `variants/verify/go/verify.sh` → `scripts/verify.sh` |
| Web front-end | `scripts/init.sh --lang node --web` | `variants/web-frontend/*` → `CLAUDE.md`, `.claude/settings.json` |
| **safe**: ask before git/python, no network | `--safety safe` | `variants/settings/safe/settings.json` → `.claude/settings.json` |
| **balanced**: tests and lint free, ask before push (default) | `--safety balanced` | `variants/settings/balanced/settings.json` |
| **autonomous**: accept edits, broad allow list, devcontainer only | `--safety autonomous` | `variants/settings/autonomous/settings.json` |

When you are done choosing, `scripts/init.sh --prune --yes` deletes `variants/` and the files that only matter to this starter repo.

## Profiles: standalone (default) and the orchestrator profile (optional)

Everything above is the **standalone** profile: it works for one developer with any agent and assumes nothing about how
work is handed out. The [`orchestrator/`](orchestrator/) folder is an optional overlay for teams where coordinator bots dispatch tasks
to worker agents in separate worktrees and a review bot gates the merge. It adds a
guard that makes every PR title, comment and review start with the author's bot prefix, the worker contract in
`AGENTS.md` (`BLOCKED: <question>` back to the dispatching bot, never self-merge), and the selftest cases for both.
Apply it with `orchestrator/apply.sh --prefix '🤖 **[my-bot]**'` (details: [orchestrator/README.md](orchestrator/README.md)); skip it otherwise.

## Compatibility

- **Claude Code**: every file is checked against Claude Code **2.1** (last checked: <!-- verified -->2026-12-04<!-- /verified -->).
  Hooks need `jq`; `shellcheck` is optional but recommended. macOS and Linux (bash 3.2+). On Windows, use WSL or the devcontainer.
- **Codex, Cursor, Copilot and other agents**: they read `AGENTS.md` (and `CLAUDE.md` imports it with `@AGENTS.md`),
  and `scripts/verify.sh` + CI work for any agent or human. `.claude/settings.json`, hooks, skills, subagents and `.mcp.json`
  are **Claude Code features**: other tools ignore them, so their guardrails do not apply there.
- **What runs where**: hooks, `verify.sh` and the agent's tools run on your machine (or in the devcontainer);
  CI runs on GitHub Actions; the model runs wherever your Claude Code account or model endpoint is. Bot evals
  (`evals/`) call your own model gateway, configured with `LITELLM_BASE_URL` / `LITELLM_API_KEY` secrets in CI.

## FAQ

<details><summary><b>A hook doesn't run.</b></summary>

Settings are read when a session starts: restart Claude Code, then run `/hooks` to see what it loaded.
Check that the script is executable (`chmod +x .claude/hooks/*.sh`, or `scripts/init.sh`), that `.claude/settings.json` is valid JSON
(`jq empty .claude/settings.json`), and test the hook by hand with fake input:
`echo '{"tool_name":"Bash","tool_input":{"command":"rm -rf build"}}' | .claude/hooks/block-dangerous.sh; echo $?` (expect `2`).
</details>

<details><summary><b>jq or shellcheck is missing.</b></summary>

`jq` is required: every hook reads its JSON input with it, and without it they cannot block anything.
`brew install jq shellcheck` (macOS) or `sudo apt-get install jq shellcheck` (Debian/Ubuntu). Hooks and `verify.sh` skip
`shellcheck` when it is not installed; CI installs it.
</details>

<details><summary><b>How do I turn a hook off?</b></summary>

Delete its entry under `"hooks"` in `.claude/settings.json` (the file can stay). To switch every hook off on your machine only,
put `{ "disableAllHooks": true }` in `.claude/settings.local.json` (git-ignored). Remember CI still runs `verify.sh`.
</details>

<details><summary><b>The Stop hook times out or takes too long.</b></summary>

The Stop hook runs `scripts/verify.sh --quick`; keep that under about a minute by skipping slow steps when `--quick` is passed.
The `"timeout"` on the Stop hook entry in `.claude/settings.json` is in seconds (600 in the default settings).
</details>

<details><summary><b>Can I use this in an existing repo?</b></summary>

Yes: copy the files you want (start with the beginner ones in the table), merge your existing `.claude/settings.json` by hand,
and run `scripts/init.sh` if you copied `variants/` too.
</details>

## Tiếng Việt

Bộ mẫu harness cho coding agent (Claude Code, Codex, Cursor): `CLAUDE.md`, `AGENTS.md`, hook chặn lệnh nguy hiểm,
`scripts/verify.sh` (định nghĩa "xong"), skill, subagent, CI. Mỗi file được giải thích trong
[sổ tay Harness Engineering](https://harness-engineering.camguide.app/vi/) (bản tiếng Việt).

1. Bấm **Use this template** (hoặc `git clone --depth 1`).
2. Chạy `scripts/init.sh`: chọn ngôn ngữ (python / node / go) và mức an toàn (safe / balanced / autonomous).
3. Mở Claude Code trong thư mục, gõ `/hooks` để xem hook đã nạp, rồi sửa `CLAUDE.md`, `AGENTS.md` cho đúng dự án của bạn.

Các bản biến thể nằm trong `variants/` (xem [VARIANTS.md](VARIANTS.md)). Thư mục `orchestrator/` là profile tuỳ chọn cho team có
bot điều phối giao việc cho worker và bot review chặn merge: chạy `orchestrator/apply.sh --prefix '🤖 **[my-bot]**'` để thêm
(xem [orchestrator/README.md](orchestrator/README.md)); làm một mình thì bỏ qua. Báo lỗi hoặc góp ý: mở issue (có mẫu sẵn) hoặc
hỏi trong [Discussions](https://github.com/legiaquan/harness-starter/discussions). Xem [cấu trúc harness](https://harness-engineering.camguide.app/vi/harness-structure/) để biết từng file dùng khi nào.

## Contributing

Pull requests are welcome: template fixes, new variants, better hooks. Read [CONTRIBUTING.md](CONTRIBUTING.md) first:
this repo is exported from the handbook's source, so merged changes are ported back there and sync out again.
Please follow the [Code of Conduct](CODE_OF_CONDUCT.md), and report security problems privately ([SECURITY.md](SECURITY.md)).

## License and credits

[MIT](LICENSE). Built for the [Harness Engineering handbook](https://harness-engineering.camguide.app/).
Thanks to [ai-boost/awesome-harness-engineering](https://github.com/ai-boost/awesome-harness-engineering) for the map of the field,
to the [Claude Code documentation](https://docs.anthropic.com/en/docs/claude-code) for hooks and settings,
and to the [Contributor Covenant](https://www.contributor-covenant.org/).

If these templates saved you a mistake, [star the repo](https://github.com/legiaquan/harness-starter) so others find it.
