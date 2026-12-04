---
trigger: always_on
description: Consult the graphify knowledge graph at graphify-out/ for codebase and architecture questions.
---

# graphify (code knowledge graph)

- For codebase or architecture questions, when `graphify-out/graph.json` exists, first run `graphify query "<question>"`
  (or the MCP `query_graph`); `graphify path "<A>" "<B>"` for relationships, `graphify explain "<concept>"` for one
  concept. Read raw files for the lines the graph located.
- `graphify-out/GRAPH_REPORT.md` only for an architecture review, or when the commands above are not enough.
- After changing code, run `graphify update .`. The graph is gitignored; a missing graph is normal.
