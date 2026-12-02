# Variants

The repo root is one complete harness: **Python + balanced settings**. `variants/` holds the alternatives.
Pick with `scripts/init.sh`, or copy a file over its root counterpart by hand. Each variant is a whole file, not a patch,
so you can diff it against the root to see exactly what changes: `diff .claude/settings.json variants/settings/safe/settings.json`.

## Settings (safety level) → `.claude/settings.json`

| Variant | For | What changes |
|---|---|---|
| `variants/settings/minimal/` | Your first day with hooks | A few deny rules and one hook (`block-dangerous.sh`). |
| `variants/settings/safe/` | Repos with real data, or agents running unattended | Asks before any `git`, `python`, `docker`; denies network (`curl`, `wget`, `ssh`, `WebFetch`) and reading `~/.ssh`, `~/.aws`; `protect-files.sh` also guards `Read`; bypass mode disabled. |
| `variants/settings/balanced/` | **Default** (same as the root file) | Tests, lint and `verify.sh` run freely; asks before `git push`, `pip install` and config edits; all 5 hooks. |
| `variants/settings/autonomous/` | High-trust agents **inside a devcontainer or sandbox** | `acceptEdits` mode and a broad allow list (Python, Node and Go tools, `git commit`, `WebFetch`); still asks before `git push` and edits to `.github/` or `.claude/`; still denies secrets, `rm -rf`, force push; all 5 hooks. |
| `variants/settings/local/` | Your machine only | Example `settings.local.json`: copy to `.claude/settings.local.json` (git-ignored, never commit it). |

`scripts/init.sh --safety safe|balanced|autonomous` copies one of the first four into place.

## Definition of Done → `scripts/verify.sh`

| Variant | Steps (each skipped, never faked, when the project doesn't have it yet) |
|---|---|
| root `scripts/verify.sh` (Python) | ruff (lint + format) · mypy · shellcheck · pytest · scenario ↔ eval check · bot evals |
| `variants/verify/python/` | Copy of the root file, so you can switch back after trying another language. |
| `variants/verify/node/` | `npm ci` if needed · `npm run lint` · `typecheck` script or `tsc --noEmit` · shellcheck · `npm test` · `build` and `e2e` (skipped with `--quick`) |
| `variants/verify/go/` | gofmt · go vet · staticcheck (if installed) · shellcheck · `go test -race` (`-short`, no race with `--quick`) |
| `variants/verify/lint-on-edit/` | Not a `verify.sh`: a light `settings.json` with only `block-dangerous.sh` and the `lint-on-edit.sh` hook, for when you want instant lint feedback before you have a full `verify.sh`. |

`scripts/init.sh --lang python|node|go` copies the matching `verify.sh`. Every variant prints `verify.sh: GREEN` on success,
and keeps `--quick` under about a minute for the Stop hook.

## Project type → `CLAUDE.md`

| Variant | For |
|---|---|
| `variants/web-frontend/CLAUDE.md` | A TypeScript + React web app: commands, map, surprises and a "check UI changes in a real browser" rule. |
| `variants/web-frontend/settings.json` | Balanced settings with npm, Vitest and Playwright allowed; asks before installs and config edits; denies `npm publish`. |

`scripts/init.sh --web` copies both (the settings only at the balanced level).

## Done choosing?

`scripts/init.sh --prune --yes` deletes `variants/`, this file, and the files that belong to the starter repo rather than
your project (its CHANGELOG, CODEOWNERS, issue forms, template CI).
