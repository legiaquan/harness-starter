# Lessons learned: rules (always loaded)

<!-- No `paths:` frontmatter, so Claude Code loads this file in EVERY session: keep it short (scripts/check-harness.sh
     caps each rule file at 6 KB and everything always loaded at 20 KB). One line per rule learned the hard way; the
     story (what broke, why, the guard) goes in docs/lessons.md, which is NOT auto-loaded. A rule that a hook, test or
     CI step enforces can be compressed or removed here: the machine remembers it. -->

New lines go right below `Format:` (`/fix-from-lesson`). `automated:` says what enforces the rule:
hook · selftest (`.claude/hooks/selftest.cases`) · test (unit/eval) · ci (a verify.sh step or CI job) ·
no (prose only: automate it within 2 weeks).

Format: `- YYYY-MM-DD · <rule> · automated: hook|selftest|test|ci|no (<guardrail>)`

- 2026-12-04 · Hooks fail closed without jq; no push to main (a bare push on main too), no `--no-verify` · automated: selftest (nojq-*, main-cmd cases)
- 2026-12-04 · Agents that write or judge use `model: opus`; `inherit` only for read-only agents · automated: ci (check-harness.sh)
- 2026-12-04 · Always-loaded context ≤ 20 KB, each rule file ≤ 6 KB; stories go to docs/lessons.md · automated: ci (check-harness.sh)
- 2026-12-04 · The stop gate checks only this branch's and this worktree's changes · automated: ci (scripts/test-stop-gate.sh)
- 2026-12-04 · A command naming a secret file may only be ls/test/stat/git status|check-ignore|ls-files (allowlist); read it the way the shell does: segments, quotes, $'..', backslashes, braces, globs, any case; commit/PR text is not a read · automated: selftest (block-dangerous cases)
- 2026-12-04 · Secret files are gitignored, unreadable and never printed; `.env.example` stays readable · automated: selftest, ci (check-harness.sh)
- 2026-12-01 · Never say "done" while `scripts/verify.sh` is red · automated: hook (stop-gate.sh)
- 2026-11-28 · Never promise a refund before `check_refund_policy` ran · automated: test (evals/cases/refund-policy.yaml)
