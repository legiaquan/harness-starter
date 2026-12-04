---
paths:
  - "**/*.{go,ts,tsx,js,jsx,mjs,py,kt,kts,java,rs,swift,rb,php,cs,dart,c,cc,cpp,h}"
---
# graphify (code knowledge graph)

- When `graphify-out/graph.json` exists, ask the graph before a broad search: `graphify query "<question>"`,
  `graphify path "<A>" "<B>"` for relationships, `graphify explain "<concept>"` for one concept. Read raw files for the
  lines the graph located.
- `graphify-out/GRAPH_REPORT.md` only for an architecture review, or when query/path/explain are not enough.
- After changing code, run `graphify update .` (AST only, no API cost). The graph is gitignored: every machine and
  worktree builds its own, so a missing graph is normal; carry on without it.
- Subagents that explore code may use these commands; others don't need them.
