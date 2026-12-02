# Changelog

All notable changes to this template library. Versions follow [Semantic Versioning](https://semver.org/):
a major version for a change that breaks a copied harness (a hook's exit codes, a settings key), minor for new templates
or variants, patch for fixes. Every sync from the handbook source adds a line under **Unreleased** with its date,
summary and source commit; a release moves those lines under a version and tags it.

## [Unreleased]

- 2026-12-02: feat(starter): public harness-starter repo export + auto-sync (#2) (.claude/agents/eval-runner.md, .claude/agents/implementer.md, .claude/agents/planner.md, .claude/agents/prompt-reviewer.md, .claude/agents/scout.md; source `4dee353`)

## [0.1.0] - 2026-12-02

First public release.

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
