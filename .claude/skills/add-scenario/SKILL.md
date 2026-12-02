---
name: add-scenario
description: Adds a new support scenario to the chatbot (bot/scenarios) together with eval cases. Use when the user says "add a scenario", "the bot needs to handle ...", "make a scenario for ...".
---

<!-- Skill = a packaged procedure. The agent sees only `description` until it's needed, then loads the rest
     (progressive disclosure). Write the steps as a checkable checklist, not prose. -->

# Add a scenario

1. Ask if anything is missing: the triggering intent, the tools it needs, when to hand off to a human.
2. Generate the files with the generator, don't create them by hand:
   `scripts/new-scenario.sh <name-in-kebab-case>`
   → creates `bot/scenarios/<name>.yaml` and `evals/cases/<name>.yaml`.
3. Fill in the scenario: `trigger`, `steps`, `allowed_tools` (minimal), `escalate_when`.
4. Write at least 3 eval cases: a normal case, a missing-information case, a must-hand-off case.
   Each case has a computational check (`must_call_tool` / `must_not_contain`) alongside `judge`.
5. Add the new intent to `bot/router/` if it isn't there, plus a classification test in `tests/test_router.py`.
6. Run `python evals/run.py --case <name>*` → everything must pass, then `scripts/verify.sh`.
7. Add a line to `docs/progress.md`: new scenario, number of eval cases, pass rate.

Done when: step 6 is green and the `prompt-reviewer` subagent reports no serious problems.
