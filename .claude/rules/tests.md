---
paths: ["tests/**", "evals/**"]
---

<!-- Path-scoped rules for tests and evals: stops the "edit the test until it's green" habit instead of fixing the code. -->

# Rules for tests and evals

- Don't delete, skip or loosen the assertions of a failing test to make it green. A red test is information.
- Fixing a bug: write a test/eval that reproduces it (RED) first, then fix the code until GREEN.
- Tests don't call the real model and don't use the network; use fixtures in `tests/fixtures/`.
- Eval cases taken from real conversations must mask personal data (names, phone numbers, addresses, real order IDs).
- Every eval case has a unique `id` and at least one computational check (`must_call_tool`, `must_not_contain`)
  alongside `judge`; a judge on its own drifts easily.
- Evals run k times (default k=3) and report pass^k, not just pass@1.
