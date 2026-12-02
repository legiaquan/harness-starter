# Plan NNN: <task name>

<!-- Plan template for long work (over 30 minutes or several sessions). Rename the file to 001-<name>.md.
     The plan is a contract between you and the agent: changing a plan is cheap, changing written code is expensive. -->

**Goal:** <one sentence: what the user/customer gets>
**Out of scope:** <what you are NOT doing this time>
**Risks:** <where it's easy to go wrong, external dependencies>

## Milestone 1: <milestone name>
- Work: <what to do, which files>
- Done when: `<runnable command>` is green (e.g. `pytest -q tests/test_order_tool.py`)

## Milestone 2: <milestone name>
- Work: <...>
- Done when: `python evals/run.py --case order_*` passes 3/3

## Milestone 3: clean up and log
- Work: update CLAUDE.md if there are new commands; add a line to docs/lessons.md if you hit a mistake worth remembering
- Done when: `scripts/verify.sh` is green

## Open questions
- <questions a human must answer before the related milestone>
