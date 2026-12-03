## What and why

<!-- One or two sentences: which template changes, and which agent mistake or pain it fixes. -->

## Checklist

- [ ] `.github/scripts/test-starter.sh static` is green (CI runs it, plus `init.sh` on Linux and macOS)
- [ ] Changed a hook: added a blocked and an allowed case to `.claude/hooks/selftest.cases`
- [ ] Changed the harness rules: `scripts/check-harness.sh` and `scripts/test-check-harness.sh` are green
- [ ] Changed `scripts/verify.sh` or a variant: `scripts/verify.sh --quick` still ends with `verify.sh: GREEN` on the bare template
- [ ] Added, removed or renamed a file: updated the table in `README.md` (and `VARIANTS.md` for a variant)
- [ ] No real secrets, tokens, emails or internal hostnames (use `example.com`)

This repo is exported from the handbook's source: once merged, the change is ported back there and
syncs out again. See [CONTRIBUTING.md](../CONTRIBUTING.md).
