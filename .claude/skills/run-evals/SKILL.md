---
name: run-evals
description: Runs the chatbot behaviour evals and compares with the previous run. Use after changing a prompt, scenario, guardrail or the model in LiteLLM, or when the user asks "has the bot got worse".
---

<!-- An eval-running skill: standardises how you measure so every comparison is fair (same k, same cases). -->

# Run evals

1. Record the version under test: `git rev-parse --short HEAD` and the model in `litellm/config.yaml`.
2. Run the full suite with k=3: `python evals/run.py --k 3 --out evals/results/$(date +%F)-<label>.json`
3. Compare with the previous run: `python evals/run.py --compare evals/results/<old>.json evals/results/<new>.json`
4. Report as a table: overall pass^3, newly red cases, newly green cases, average cost and latency.
5. Newly red case → open its trace (observability) and read it before concluding; don't guess.
6. Don't edit cases to make them green. If a case is genuinely wrong (bad expectation), record why in `docs/lessons.md`.

Done when: there is a results file in `evals/results/` and a comparison table in your answer.
