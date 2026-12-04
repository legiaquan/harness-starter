---
name: new-agent
description: Adds a subagent to this repo with the right tools, model and limits, by walking the agent-tooling decision tree, then re-runs the harness checks. Use when asked to "add an agent", "make a subagent for ...", or when a task keeps needing the same specialist. Not for editing an existing agent's prompt only.
---

# /new-agent: one agent, every tool justified

## 1. Purpose
One sentence: what the agent does and **when** the main agent should delegate to it (this becomes `description`).
Name: lowercase-hyphen, the file is `.claude/agents/<name>.md`.

## 2. Walk the tree (write one line per step in the PR: attached or not, and why)
a. **Does it write?** Yes → `model: opus`, no web tools, no MCP server that reads outside content, `maxTurns`.
   No → `disallowedTools: Edit, Write` (and `model: inherit`/`haiku` is allowed).
b. **Library docs?** → `context7` in its own `mcpServers` (never the shared `.mcp.json`), and `mcp__context7__*` in `tools`.
c. **This repo's language** → the matching LSP plugin (typescript, pyright, gopls, rust-analyzer, kotlin, jdtls,
   swift...) and `LSP` in `tools`, only if the plugin is installed (`claude plugin list`); otherwise propose installing it.
d. **Browser or screenshots?** → `playwright` in its `mcpServers`, only for a QA/evidence agent.
e. **Data or infrastructure (DB, cloud)?** → the vendor's MCP, read-only credentials, in its `mcpServers`, secrets as `${VAR}`.
f. **Web for policies or standards?** → only a read-only agent; WebFetch limited to the needed domains in
   `.claude/settings.json` `permissions.allow` (e.g. `WebFetch(domain:developer.android.com)`).
g. **Preloaded skills?** → only short skills it needs every time (`skills:` injects the full text; ≤ 6 KB each).
h. **Pure lookup?** → `model: haiku`, `effort: low`, `omitClaudeMd: true`.

## 3. Write the file
Frontmatter: `name`, `description`, `tools` (comma-separated; list the MCP/LSP tools from steps b–e), `disallowedTools`,
`model` (alias, never a pinned id), `maxTurns`, optional `mcpServers`, `skills`, `effort`, `omitClaudeMd`.
Body: the role, its inputs, its output contract (verdict, issues as `file:line`, evidence) and
`BLOCKED: <question>` when it needs a decision.

## 4. Check
`scripts/check-harness.sh` (model, maxTurns, lethal trifecta, MCP tools vs servers, preload size) and, if the
harness-setup skill is installed, its `scripts/validate-harness.sh . --run-selftest`. Both must pass before the PR.

## Done when
- [ ] The agent file exists with every field the tree asked for, and the PR lists one line per step a–h.
- [ ] `scripts/check-harness.sh` PASS (paste the last line).
- [ ] CLAUDE.md's agent table has a row for it (name, model, writes?, use for).
