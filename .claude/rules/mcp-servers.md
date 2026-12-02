---
paths: ["bot/mcp-servers/**"]
---

<!-- Path-scoped rules: Claude Code loads this file only when the agent reads/edits a file matching `paths`.
     Keep it short: every line is a checkable rule. -->

# Rules for business MCP tools

- Every tool has a docstring that says: what it does, example parameters, what it returns on error. The model only reads the docstring.
- Parameters use strict types (`Literal`, regex, min/max), never a free-form `dict`.
- Errors return `{"error": "<code>", "hint": "<what the model should do next>"}`; never let an exception escape.
- Tools that **write** data (create a ticket, refund, change an address) must have `requires_approval=True`.
- Keep results compact: only the fields the model needs; truncate long lists (10 items at most).
- Don't read secret environment variables inside a tool; take configuration from the `ctx` the server passes in.
- Every new tool: add tests in `tests/mcp/` and at least one eval case that calls it.
