# Changelog

All notable changes to this template library. Versions follow [Semantic Versioning](https://semver.org/):
a major version for a change that breaks a copied harness (a hook's exit codes, a settings key), minor for new templates
or variants, patch for fixes. Every sync from the handbook source adds a line under **Unreleased** with its date,
summary and source commit; a release moves those lines under a version and tags it.

## [Unreleased]

- 2026-12-04: templates updated (.claude/harness.json, .claude/hooks/block-dangerous.sh, .claude/hooks/selftest.cases +8 more; source `a371c72`)
- 2026-12-04: harness-setup: fixes from the real-repo trial, sync-install nits from #12 (#15) (scripts/harness-health.sh, scripts/test-check-harness.sh, scripts/test-stop-gate.sh; source `cfc480c`)
- 2026-12-04: ci: split sync-starter (key only in a push job), SHA-pin every action, pin pip, private-list commit  (.github/workflows/ci.yml, .github/workflows/template-test.yml, .github/workflows/ui-evidence.yml +1 more; source `4f80d2a`)
- 2026-12-04: templates updated (.claude/harness.json, .claude/hooks/block-dangerous.sh, .claude/hooks/lib/hits.sh +28 more; source `6c59a20`)
- 2026-12-04: templates updated (.claude/hooks/lib/shell-words.sh, .claude/hooks/selftest.cases, .github/manifest.json +19 more; source `d47a2f9`)
- 2026-12-04: templates updated (.claude/hooks/block-dangerous.sh, .claude/hooks/lib/shell-words.sh, .claude/hooks/protect-files.sh +18 more; source `1f95eef`)
- 2026-12-03: templates updated (.claude/agents/eval-runner.md, .claude/agents/implementer.md, .claude/agents/planner.md +46 more; source `8442692`)
- 2026-12-02: fix(starter): narrower README file table, real usage for relocated settings (#5) (.github/manifest.json, README.md; source `3170404`)
- 2026-12-02: chore(templates): bump actions/checkout and setup-python to v7 (#3) (.github/workflows/ci.yml, .github/workflows/template-test.yml; source `5002116`)

## [0.1.0] - 2026-12-02

First public release, exported from the handbook source (source `4dee353`).

### Added
- The handbook's template library: `CLAUDE.md`, `AGENTS.md`, `.claude/` (settings, 5 hooks, 3 rules, 4 skills, 6 subagents),
  `.mcp.json`, `scripts/verify.sh`, `docs/` (plan template, progress, lessons log), an eval case, CI and a devcontainer.
- `variants/`: settings at four levels (minimal, safe, balanced, autonomous) plus a local example; `verify.sh` for Python, Node and Go;
  a lint-on-edit settings file; a web front-end `CLAUDE.md` and settings.
- `scripts/init.sh`: picks language and safety level, makes hooks executable, checks tools, `--prune` removes starter-only files.
- Community files: README (EN + VI), CONTRIBUTING, Code of Conduct, SECURITY, issue forms, PR template, Dependabot, CODEOWNERS.
- `template-test` CI: shellcheck, JSON/YAML, hook tests with fake input, `init.sh` for 3 languages on Linux and macOS.

[Unreleased]: https://github.com/legiaquan/harness-starter/compare/v0.1.0...HEAD
[0.1.0]: https://github.com/legiaquan/harness-starter/releases/tag/v0.1.0
