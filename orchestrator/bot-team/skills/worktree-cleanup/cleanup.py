#!/usr/bin/env python3
"""Remove an orchestrator worktree once its code is on GitHub, and bring each main checkout up to date.

Usage:
  cleanup.py --repo <owner/repo> --pr <n>   # one PR that was just merged or closed
  cleanup.py --sweep                         # every worktree
  add --dry-run to only print

A worktree is removed only when all three hold: its branch's PR is MERGED or CLOSED; no uncommitted changes; no
commit missing from the remote. Otherwise it is kept, with the reason. The main worktree (the repo folder) and
branches are never removed. A detached HEAD must be idle for 48 hours first (a worker may have just made it).
Any error (git or gh failing, a missing activity time, an unknown PR head) keeps the worktree: an error is never
read as "clean" or "nothing ahead".
Env: ORCHESTRATOR_CLI (required: the coordinator CLI with `worktree list --json` and `worktree rm`),
     CLEANUP_LOG (default: cleanup.log next to this script).
"""

import argparse
import json
import os
import pathlib
import subprocess
import time

CLI = os.environ.get("ORCHESTRATOR_CLI", "")
LOG = pathlib.Path(
    os.environ.get("CLEANUP_LOG") or pathlib.Path(__file__).with_name("cleanup.log")
)
IDLE_HOURS = 48


def run(cmd, cwd=None):
    r = subprocess.run(cmd, check=False, cwd=cwd, capture_output=True, text=True)
    return r.returncode, r.stdout.strip()


def worktrees():
    if not CLI:
        raise SystemExit("cleanup.py: set ORCHESTRATOR_CLI to the coordinator CLI")
    code, out = run([CLI, "worktree", "list", "--json"])
    if code != 0:
        raise SystemExit(f"cleanup.py: {CLI} worktree list failed")
    return json.loads(out)["result"]["worktrees"]


def repo_of(path):
    _, url = run(["git", "remote", "get-url", "origin"], path)
    if "github.com" not in url:
        return ""
    return url.split("github.com")[-1].lstrip(":/").removesuffix(".git")


def pr_state(repo, branch):
    code, out = run(
        [
            "gh",
            "pr",
            "list",
            "-R",
            repo,
            "--head",
            branch,
            "--state",
            "all",
            "--json",
            "number,state",
            "--jq",
            'map(.state)|join(",")',
        ]
    )
    return out if code == 0 else "ERR"


def check(w, repo=None):
    p = w["path"]
    if w.get("isMainWorktree") or not os.path.isdir(p):
        return None, "main worktree, or no longer on disk"
    branch = (w.get("branch") or "").replace("refs/heads/", "")
    repo = repo or repo_of(p)
    code, dirty = run(["git", "status", "--porcelain"], p)
    if code != 0:
        return False, "git status failed"
    if dirty:
        return False, "uncommitted changes"
    code, ahead = run(["git", "rev-list", "--count", "HEAD", "--not", "--remotes"], p)
    if code != 0 or not ahead.isdigit():
        return False, "cannot count commits missing from the remote"
    if ahead != "0":
        return False, f"{ahead} commits not on the remote"
    if not branch:
        last = w.get("lastActivityAt")
        if not isinstance(last, (int, float)) or last <= 0:
            return False, "detached HEAD with no activity time"
        idle_h = (time.time() * 1000 - last) / 3600000
        if idle_h < IDLE_HOURS:
            return (
                False,
                "detached HEAD, active recently (a worker may have just made it)",
            )
        return True, f"detached HEAD, clean, idle {idle_h:.0f} hours"
    states = pr_state(repo, branch) if repo else ""
    if states == "ERR":
        return False, "cannot read the PR"
    if "OPEN" in states:
        return False, "PR still open"
    if not states:
        return False, "branch has no PR"
    return True, f"PR {states.lower()}"


def sync_main(repo, all_wts):
    """Fast-forward each main checkout of the repo to its default branch (never anything else)."""
    code, base = run(
        [
            "gh",
            "repo",
            "view",
            repo,
            "--json",
            "defaultBranchRef",
            "--jq",
            ".defaultBranchRef.name",
        ]
    )
    if code != 0 or not base:
        return [(repo, "cannot read the default branch: not synced")]
    mains = [
        w
        for w in all_wts
        if w.get("isMainWorktree")
        and os.path.isdir(w["path"])
        and repo_of(w["path"]) == repo
    ]
    out = []
    for w in mains:
        p = w["path"]
        run(["git", "fetch", "origin", "--prune"], p)
        _, cur = run(["git", "branch", "--show-current"], p)
        c1, dirty = run(["git", "status", "--porcelain", "--untracked-files=no"], p)
        c2, ahead = run(["git", "rev-list", "--count", "HEAD", "--not", "--remotes"], p)
        if c1 != 0 or c2 != 0:
            out.append((p, "git failed: not synced"))
            continue
        if (
            cur
            and cur != base
            and not dirty
            and ahead == "0"
            and pr_state(repo, cur) == "MERGED"
        ):
            # The branch checked out in the main folder is merged: go back to the default branch.
            code, _ = run(["git", "switch", base], p)
            if code == 0:
                cur = base
        if cur == base and not dirty:
            code, msg = run(["git", "merge", "--ff-only", f"origin/{base}"], p)
            out.append(
                (
                    p,
                    "fast-forwarded"
                    if code == 0
                    else "cannot fast-forward: " + msg[-150:],
                )
            )
        elif cur == base:
            out.append((p, f"on {base} with uncommitted edits, fetch only"))
        else:
            # The default branch is not checked out here: update the local ref (git refuses a non-fast-forward).
            code, msg = run(["git", "fetch", "origin", f"{base}:{base}"], p)
            out.append(
                (
                    p,
                    f"on {cur}; local {base} "
                    + ("updated" if code == 0 else "kept: " + msg[-150:]),
                )
            )
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--repo")
    ap.add_argument("--pr", type=int)
    ap.add_argument("--sweep", action="store_true")
    ap.add_argument("--dry-run", action="store_true")
    a = ap.parse_args()
    targets = worktrees()
    if a.pr:
        if not a.repo:
            ap.error("--pr needs --repo")
        code, head = run(
            [
                "gh",
                "pr",
                "view",
                str(a.pr),
                "-R",
                a.repo,
                "--json",
                "headRefName",
                "--jq",
                ".headRefName",
            ]
        )
        if code != 0 or not head:
            raise SystemExit(
                f"cleanup.py: cannot read the head branch of PR {a.pr}; nothing removed"
            )
        targets = [
            w
            for w in targets
            if (w.get("branch") or "").replace("refs/heads/", "") == head
            and repo_of(w["path"]) == a.repo
        ]
    elif not a.sweep:
        ap.error("needs --pr or --sweep")
    removed, kept = [], []
    for w in targets:
        ok, why = check(w, a.repo if a.pr else None)
        if ok is None:
            continue
        if ok and not a.dry_run:
            code, out = run([CLI, "worktree", "rm", "--worktree", "id:" + w["id"]])
            ok = code == 0
            why = why if ok else "worktree rm failed: " + out[-200:]
        (removed if ok else kept).append((w["path"], why))
    stamp = time.strftime("%Y-%m-%dT%H:%M:%S")
    with LOG.open("a") as f:
        for p, why in removed:
            f.write(f"{stamp}\tremoved\t{p}\t{why}\n")
        for p, why in kept:
            f.write(f"{stamp}\tkept\t{p}\t{why}\n")
    synced = []
    if not a.dry_run:
        all_wts = worktrees()
        repos = (
            [a.repo]
            if a.pr
            else sorted(
                {
                    repo_of(w["path"])
                    for w in all_wts
                    if w.get("isMainWorktree") and os.path.isdir(w["path"])
                }
                - {""}
            )
        )
        for r in repos:
            synced += sync_main(r, all_wts)
        with LOG.open("a") as f:
            for p, why in synced:
                f.write(f"{stamp}\tsync\t{p}\t{why}\n")
    print(
        json.dumps(
            {"removed": removed, "kept": kept, "synced": synced, "dry_run": a.dry_run},
            ensure_ascii=False,
        )
    )


if __name__ == "__main__":
    main()
