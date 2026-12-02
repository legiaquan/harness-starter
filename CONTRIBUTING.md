# Contributing

Thanks for helping make these templates better. Fixes, new variants and sharper hooks are all welcome.

## How this repo works

This repo is **exported** from the source of the [Harness Engineering handbook](https://harness-engineering.camguide.app/),
where every template is also shown and explained. A GitHub Action in the handbook repo copies the templates here on every change,
with a commit message that names the source commit (`sync: <sha> — ...`). So:

1. You open a PR here. CI (`template-test`) runs shellcheck, JSON/YAML checks, hook tests with fake input, and
   `scripts/init.sh` for Python, Node and Go on Linux and macOS.
2. A maintainer reviews it: does it prevent a real agent mistake, is it small and readable, does it stay safe by default?
3. Once approved, the change is merged here **and** applied to the handbook source, so the next sync keeps it
   (otherwise the sync would overwrite it). The PR gets a comment linking the sync commit that carries it.

Changes to the explanations themselves (the lessons) belong on the handbook site: use the
"Report an error on this page" link at the bottom of any lesson, which opens a pre-filled issue here.

## Before you open a PR

- Run the checks locally: `.github/scripts/test-starter.sh static` and `.github/scripts/test-starter.sh init python`
  (needs `jq`, `shellcheck`, `python3` with PyYAML).
- **Hooks**: keep them small, `set -euo pipefail`, read input with `jq`, exit `2` with a reason on stderr to block.
  Add at least one blocked and one allowed case to `.github/scripts/test-starter.sh`.
- **verify.sh variants**: skip a step the project doesn't have yet (print `skipped: ...`), never fake a green;
  keep `--quick` under about a minute.
- **Settings**: point only to hooks that exist; explain any new permission in `VARIANTS.md`.
- **No secrets**: no real tokens, keys, emails or internal hostnames. Use `example.com`.
- Added, removed or renamed a file? Update the tables in `README.md` / `VARIANTS.md`.
- Write in plain English; one idea per comment line; explain *why*, not what.

## Issues and questions

- Bug in a template, bug in the site's content, or an idea: use the [issue forms](https://github.com/legiaquan/harness-starter/issues/new/choose).
- Questions: [Discussions → Q&A](https://github.com/legiaquan/harness-starter/discussions/categories/q-a).
- Security problems: privately, see [SECURITY.md](SECURITY.md).

By contributing you agree to follow the [Code of Conduct](CODE_OF_CONDUCT.md) and that your contribution is licensed under the [MIT License](LICENSE).
