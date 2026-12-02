# Security policy

## Reporting a vulnerability

Please **do not open a public issue** for a security problem. Use GitHub's private reporting instead:
[Report a vulnerability](https://github.com/legiaquan/harness-starter/security/advisories/new)
(Security tab → "Report a vulnerability"). Only the maintainers can see it.

Include the file, what an attacker (or a misbehaving agent) can do, and the smallest input that shows it,
for a hook usually the JSON piped to it on stdin. You should get a first reply within 7 days.

What counts here, for example:

- a guardrail hook (`block-dangerous.sh`, `protect-files.sh`) that a simple rewording of the command gets past
  in a way the comments do not already admit;
- a settings file or variant that allows more than its README/VARIANTS.md entry says;
- a template that leaks secrets, or tells users to put them somewhere unsafe.

## Before you enable these templates

These files **run commands on your machine**. Hooks run on every tool call with your user's permissions,
`scripts/verify.sh` runs your test tools, `.mcp.json` starts MCP servers with `npx`, and the `autonomous`
settings let the agent edit without asking. Read each file before you turn it on.

The guardrail hooks are a seatbelt, not a sandbox: they match command text, and a determined agent or a
prompt injection can phrase a command they do not recognise. For unattended or `autonomous` runs, use the
devcontainer (`.devcontainer/`) or another sandbox, and keep real secrets out of the workspace.

## Supported versions

Only the latest `main` is supported. Templates are checked against the Claude Code version listed in
the README ("Compatibility").
