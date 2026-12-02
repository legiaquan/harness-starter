---
name: add-mcp-tool
description: Adds a business MCP tool to the chatbot (bot/mcp-servers) with a strict schema and {error, hint} errors. Use when the bot needs to look up or act on new data, e.g. "add a tool to look up shipping fees".
---

<!-- A skill for work you repeat. The detailed rules live in .claude/rules/mcp-servers.md and load automatically
     when the agent opens a file in bot/mcp-servers/, so the skill only needs the steps. -->

# Add an MCP tool

1. Decide whether the tool **reads** or **writes**. Writes → `requires_approval=True` is mandatory, and ask a human before merging.
2. Write the docstring before the code: what it does, example parameters, what it returns on success, what it returns on error.
3. Write tests first (RED) in `tests/mcp/test_<tool>.py`: a valid case, a bad-parameter case, a not-found case.
4. Implement the tool in `bot/mcp-servers/<group>.py`. Errors return `{"error": ..., "hint": ...}`; don't raise.
5. Add the tool name to `allowed_tools` of the right scenario (not to every scenario).
6. Add an eval case that requires calling the tool (`must_call_tool: <name>`).
7. Run `pytest -q tests/mcp`, then `scripts/verify.sh`.

Done when: tests and verify are green; the `security-reviewer` subagent has reviewed it if the tool writes data.
