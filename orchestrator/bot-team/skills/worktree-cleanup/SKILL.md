---
name: worktree-cleanup
description: Remove worker worktrees whose work is done and bring each repo's main checkout up to date. Use when the owner asks to clean worktrees, when the disk is full, or when the main checkout lacks new code. The "clean worktree when a PR merges or closes" automation runs the same script.
---

# Clean worktrees and sync main

## Run
```bash
python3 -I <bots dir>/<LEAD_BOT>/skills/worktree-cleanup/cleanup.py --sweep --dry-run   # preview
python3 -I <bots dir>/<LEAD_BOT>/skills/worktree-cleanup/cleanup.py --sweep             # remove + sync main
python3 -I <bots dir>/<LEAD_BOT>/skills/worktree-cleanup/cleanup.py --repo <owner/repo> --pr <n>
```
Log: `cleanup.log` next to the script (or `$CLEANUP_LOG`). The coordinator CLI is `$ORCHESTRATOR_CLI` (required).

## Rules (the script applies them)
- A worktree is removed only when all three hold: its branch's PR is MERGED or CLOSED, no uncommitted changes, no
  commit missing from the remote.
- Detached HEAD (no branch): removed only after 48 idle hours, since a worker may have just created it.
- Never the main worktree (the repo folder), never a branch.
- Main checkout: always fetch. On main and clean: fast-forward. On a merged branch and clean: switch back to main.
  Anything else: only update the local main ref.

## When the disk is full
Check free space first. Build output (`build/`, `.gradle/`, `node_modules/`) in idle worktrees can be removed (it is
regenerated). A worktree with unpushed changes goes to the bot that owns it; never delete it yourself.

## Done when
The script printed `removed`, `kept` and `synced`, every kept worktree has a reason, and the owner got the number
removed and the free disk space after.
