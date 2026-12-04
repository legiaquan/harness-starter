---
name: worker-spec
description: The required spec template whenever this bot hands code work to a worker (a new worker, or new work sent to a running one). Use it every time, even for a small change, so the model, the harness gate, UI screenshots, the PR prefix, the commit trailer and the report format are never forgotten.
---

# worker-spec

Every spec for a coding worker goes through this template. It exists because the same hand-off mistakes kept coming
back: a worker on a small default model, a PR without screenshots, a worker that merged its own PR.

## 1. Start the worker

Start the worker with the coordinator's command, always with these four:
- the task's item or ticket, so the report links back to it;
- a fresh worktree and branch (or the existing one, to continue a PR);
- an **explicit strong model** (a lighter one only for text-only changes: docs, one file);
- the spec from a file (below).

- Long specs go in a file under this bot's `plans/` folder (durable), not in a long heredoc on the command line.
- **Check the start confirmation:** the coordinator's reply must name the model you chose. Wrong or missing: stop the worker and
  start it again with the right model. Note the model on the item.
- Never leave the model to the default or `inherit`.

## 2. Spec template (copy, fill in <>)

```text
<Task name> (<bot> item <n>; asked by <owner|lead>).

Base: latest main of <owner/repo> (<sha> or newer). Own branch, one PR.
Context: <why; links to the issue, PR or plan file>.

Scope:
- <task 1>
- <task 2>
Out of scope: <what not to touch: app code, other workspaces, other open PRs>.

Harness gate (required before reporting done):
- Run the repo's done gate (scripts/verify.sh or the repo's documented equivalent). Every new rule or hook gets a
  selftest case.
- CI must be green on the PR head, including the required checks.
- UI change: run it (emulator or headless browser) and put screenshots in the PR body (rendered images, not local
  paths). No UI change: say so (label no-visual-change if the repo uses it).

PR conventions:
- PR title and every PR comment start with `<bot prefix>`.
- Every commit ends with the trailer: Co-Authored-By: Claude <Model name> <the vendor's noreply address>, matching the model
  you actually run.
- PR body: what changed and why (a short table if more than 3 areas), the test list, real command results, screenshots.

You own the pull request you open until it is ready to merge: watch its checks and reviews, fix what fails or is asked,
reply on and resolve review threads, then report. Do not merge it. Never merge from the CLI or the web UI and never
enable auto-merge. When CI is green and every review point is answered, report "ready" and stop: the review bot merges,
and the required status check rejects a merge made before its verdict.

Questions: technical questions go to <this bot> (through the coordinator's ask command), never to the owner.

Report format when done:
  PR: <url>  head: <sha>  state: <open/mergeable>
  Gate: <done gate PASS/FAIL>, selftest <x passed / y failed>, CI <green/red + failing check>
  Evidence: <screenshot links or "no UI change">
  Not run: <what and why, or "none">
  Left: <open threads/follow-ups, or "none">
Report format when blocked:
  BLOCKED: <one question>
  Tried: <what you did>  Options: <a / b>  Recommend: <a|b>
Report only evidence you actually produced. If something could not be run, say so plainly.
```

## 3. After starting the worker

- Comment on the item: the worker's id and the model from the start confirmation.
- End the turn; don't wait. When the worker reports, check the PR yourself (`gh pr view`: state, mergeable, checks,
  threads), open the screenshots, then update the item and hand over to the review bot.
- More work for a running worker: send it to that worker through the coordinator; never a second worker for the same task.

## Done when

- [ ] The start command names an explicit model; the confirmation matches it; it is on the item.
- [ ] The spec has: repo + worktree, base, scope / out of scope, the harness gate, UI screenshots, prefix, trailer, the
      "you own the pull request" paragraph, the no-merge sentence, both report formats.
- [ ] This bot doesn't merge either: a ready PR goes to the review bot.
- [ ] A long spec lives in a durable file, with its full path in the command.
