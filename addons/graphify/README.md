# graphify addon (optional)

[graphify](https://github.com/Graphify-Labs/graphify) builds a knowledge graph of the code so an agent can ask
"where is X / what calls Y" instead of grepping. Worth it for large repos or several code areas; skip it for a small
one. It is a proposal, never installed by the harness: the user installs graphify itself.

Its installers write instructions into `CLAUDE.md` (and `AGENTS.md`, `.claude/CLAUDE.md`, `.agents/`) and add hooks
that fail where graphify isn't installed. In a harness, `CLAUDE.md`/`AGENTS.md` stay free of tool sections (they are
the always-loaded budget and the shared rules), so after installing run:

```sh
graphify claude install --project        # once; it writes its skill + sections + hooks
addons/graphify/apply.sh                 # moves the sections into rule files, guards the hooks
.claude/hooks/selftest.sh && scripts/check-harness.sh
```

| What apply.sh does | Why |
|---|---|
| `## graphify` sections out of CLAUDE.md / AGENTS.md → `.claude/rules/graphify.md` (paths-scoped to code) and `.agents/rules/graphify.md`; one pointer line in AGENTS.md | keeps the always-loaded files under the byte cap; re-running `graphify ... install` writes the sections again, so run apply.sh again (the validator flags them) |
| drops the "committed graph.json is expected churn" and "put this rule in every subagent prompt" lines | the harness gitignores the graph; only code-exploring subagents need the rule |
| raw `graphify hook-guard` hooks → `.claude/hooks/graphify-guard.sh` (+ selftest cases) | does nothing where graphify is missing (CI, new machines); never `--strict`, since a fresh worktree has no graph yet and strict would block every Read |
| `graphify-out/` in `.gitignore` | parallel workers would conflict on graph.json and it goes stale fast; every machine runs `graphify update .`. Commit the graph only in a one-person repo |
| `.graphifyignore` with the secret files and large binaries | graphify sends docs, PDFs and images to a model when it builds the graph |

Cost: the rule file (~1 KB, only when code files are in play) and the hook calls. Data: graphify's semantic pass sends
content to the model API you configure; say so in the proposal. An MCP server for graphify in `.mcp.json` points at
`graphify-out/graph.json`, which won't exist until `graphify update .` has run.
