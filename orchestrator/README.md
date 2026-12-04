# orchestrator profile (optional overlay)

The harness in this repo is the **standalone** profile: it works for anyone, with any agent, and assumes nothing about
how work is handed out. This folder adds the **orchestrator profile** on top of it, for repos where coordinator bots dispatch
work to worker agents (each in its own worktree) and a review bot gates the merge.
Nothing here is needed for a single developer with one agent.

| Adds | Why |
|---|---|
| `.claude/hooks/gh-comment-guard.sh` (+ `lib/gh_comment_guard.py`, needs `python3`) | Every PR title, comment and review starts with the author's bot prefix, so people and bots see who wrote what, and metrics can count PRs per bot. The prefix list is configurable. |
| A block in `AGENTS.md` (`AGENTS.orchestrator.md`) | Workers send `BLOCKED: <question>` back to the bot that dispatched them; done = the harness gate; branch protection + the review bot's status are the merge gate; never self-merge; workers that write run on a strong model. |
| Selftest cases (`.claude/hooks/selftest.orchestrator.cases`) | 87 cases for the guard, merged into `.claude/hooks/selftest.cases`, so CI checks the guard like every other hook. |

Apply it from the repo root, once the standalone harness is in place:

```sh
orchestrator/apply.sh --prefix '🤖 **[build-bot]**' --prefix '🛡️ **[review-bot]**'
.claude/hooks/selftest.sh && scripts/check-harness.sh
```

Running it again changes nothing (it replaces its own marked blocks). To undo: `git checkout -- .claude AGENTS.md
scripts/check-harness.sh` and delete the three copied hook files. Outside the repo, the profile expects branch
protection on `main` with the checks in `.github/required-checks.txt` and the review bot's status check required.
