# Bot team templates (orchestrator profile)

The harness in each repo makes one agent safe and checkable. A **bot team** is the layer above it: long-lived bots
with fixed roles that hand work to workers, review each other's PRs and keep the team's standard. These files are
templates for that layer. The `bot-setup` skill (in harness-engineering, next to `harness-setup`) scores a team
against them (`audit`), fills the gaps (`adopt`) or builds a team from scratch (`new`). Replace every `<...>`.

| Part | Files | The standard |
|---|---|---|
| 1. Roles | `souls/` | lead (plans and routes, writes no code), app (UI), backend (API, database, infrastructure, deploys), review (reviews, CI failures, merges) |
| 2. SOUL | `souls/<role>.md` | a clear role; a `## Never` section: no spending, no deleting real things, nothing public, no messages outside the team, no product decisions without the owner, no bypassing a gate, never read/print/store secrets; only the review bot merges |
| 3. Role skills | `skills/` | lead: worktree-cleanup (team metrics optional, not scored); app: worker-spec; backend: worker-spec, deploy; review: pr-review. Each under 120 lines with a "Done when" |
| 4. Shared profile | `guards/`, `profile-settings.json` | one guard for every bot and worker (Bash + infrastructure MCP), fail closed, with a selftest and a hit log; conflicting plugins and claude.ai connectors off |
| 5. GitHub | (outside the repo) | main protected (strict, admins included, no force-push), CI jobs + the review bot's status check required |
| 6. Automations | `automations.json` | auto-review, CI failure report, worktree cleanup, dashboard update, weekly report, monthly rule pruning |
| 7. Measurement | `dashboard.example.json` | one dashboard: team score, metrics, harness per repo |

Operating rules: only the review bot merges, after its status check on the reviewed commit; a worker always gets an
explicit model and the start confirmation is checked; memory keeps only the owner's decisions, preferences and pointers
(procedures live in skills, code rules in the repo harness); a repeated mistake becomes a machine check; the owner is
asked only about product, cost and what cannot be undone.

Check the guard after every change: `guards/selftest.sh` (212 cases: one block and one allow per rule, and a ratchet case for every bypass found in review).
