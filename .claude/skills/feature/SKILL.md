---
name: feature
description: Delivers a feature or multi-part fix in one branch and one worktree. The planner writes an ordered plan, the plan is approved, tasks are implemented one at a time (by you or the implementer subagent), then reviewer checks the diff and qa-evidence verifies it. Use for changes spanning several files or areas ("implement ...", "/feature ..."). Not for one-line fixes or questions.
---

<!-- Sequential on purpose: two implementers in one worktree edit the same index, lockfiles and build output and
     overwrite each other. Parallel work = separate branches/worktrees (or separate agent sessions), one PR each. -->

# /feature: one branch, one worktree, one PR

Subagents are tools inside this worktree. **Never run two implementers in parallel in one worktree.** If the work
needs parallelism, split it into separate branches/worktrees with their own PRs and say so instead of doing it here.

## 0. Intake
Restate the request in one line. A small single-file change: do it directly, skip to step 4. Check
`git status --short` and the branch; on `main`, create a feature branch first.

## 1. Plan
Dispatch `planner` with the request. Check the plan: every task has a runnable "Done when", tasks are in dependency
order, it ends with `reviewer` and `qa-evidence`. Send it back with the concrete problem if not (at most 2 rounds).
Save it as `docs/plans/NNN-<name>.md`.

## 2. Approval
Show the plan and its open questions to the human (or whoever gave you the task) and wait for approval, unless the
task says the plan is already approved.

## 3. Implement, one task at a time
Do each task yourself, or dispatch `implementer` with a self-contained prompt (the task, the plan's goal, outputs of
earlier tasks, "touch only your task's files"). Wait for its report before starting the next task. Check each report
against the acceptance criteria and `git diff --stat`. Re-dispatch a failed task once with the concrete failure; if it
fails again, stop and report.

## 4. Review
Dispatch `reviewer` (diff vs the base branch, `docs/review-checklist.md`) and any specialist reviewer the change
needs (`security-reviewer`, `prompt-reviewer`); read-only reviewers may run together. Fix must-fix findings, then
re-review those files (at most 2 loops).

## 5. Verify and compound
Dispatch `qa-evidence` with all acceptance criteria; it returns the report path and a PR body snippet (with
screenshots for UI changes). For each must-fix finding that was a real bug: a guardrail, a line in
`.claude/rules/lessons-learned.md` and the story in `docs/lessons.md` (`/fix-from-lesson`).

## 6. PR and report
Open the PR with the real `scripts/verify.sh` summary and the screenshots snippet. Report: outcome, each task with its
agent, status and evidence, and anything NOT RUN or UNVERIFIED with the reason.

## Contract with subagents
Every subagent returns a short report: a verdict, issues as `file:line`, and evidence (commands with real output).
When it needs a decision it cannot make, it returns `BLOCKED: <question>`; you answer it or take it to the human.
Subagents never commit, push or comment on GitHub.

## Stop and ask when
open questions remain · a task fails twice · a guardrail can't be satisfied · CI, deploy or production config would
change · the diff outgrows the approved plan.
