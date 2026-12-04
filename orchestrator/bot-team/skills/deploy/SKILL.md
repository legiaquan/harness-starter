---
name: deploy
description: Deploy and roll back the backend bot's services (example stack Cloudflare Workers + D1 + secrets; replace the commands with your platform's). Use for a production deploy, a preview of a branch, a database migration, setting a secret, or a rollback.
---

# deploy

Most commands below run in a worker (started with worker-spec); the backend bot checks the result itself afterwards.
The example commands are for Cloudflare Workers (`wrangler`); keep the rules and swap the commands for another platform.

## 1. Production: only after main is green
```bash
gh run list -R <owner/repo> --branch main -L 1 --json conclusion,headSha   # must be success
git checkout main && git pull
npx wrangler deploy --dry-run
npx wrangler deploy
```
- main not green: don't deploy; write the reason on the item.
- The platform builds main by itself (Git integration): don't deploy by hand, watch that build.

## 2. Branch / preview: upload a version, never move traffic
```bash
npx wrangler versions upload --tag <branch> --message "<PR #n>"
```
Put the version id and preview URL in the PR. Never run a production deploy from a branch.

## 3. Database migrations: first, with a way back
```bash
npx wrangler d1 migrations create <db> <name>
npx wrangler d1 migrations apply <db> --local     # check first
npx wrangler d1 export <db> --remote --output backup-$(date +%Y%m%d%H%M).sql   # backup
npx wrangler d1 migrations apply <db> --remote    # before deploying the new code
```
- A migration works with the old code too (add columns/tables first; remove them in a later release).
- Every migration has a rollback note in the PR: a reverse SQL file, or point-in-time restore
  (`npx wrangler d1 time-travel restore <db> --timestamp <ISO>`).
- Never edit an applied migration; add a new one.

## 4. Secrets
```bash
npx wrangler secret put <NAME>              # production
npx wrangler secret put <NAME> --env <env>
```
- Only through the platform's secret store. Never in config files, committed local env files, code, PRs or chat.
- Local secret files are in `.gitignore`. Never ask the owner for a token; if login is missing, say which login.

## 5. Check after deploying
```bash
curl -sS -o /dev/null -w "%{http_code}\n" https://<host>/
curl -sS https://<host>/api/<health or endpoint> | head -c 500
npx wrangler deployments list | head
```
- The page returns 200 and the API returns the contracted status and body. Take the host from the deploy output.

## 6. Roll back
```bash
npx wrangler rollback [<version-id>] --message "<reason>"
```
- Broken after a deploy: roll back first, investigate after, then run section 5 again.
- Caused by a migration: follow its rollback note (section 3).
- On the item: the broken version, the running version, the cause.

## Done when
- main was green before a production deploy (`gh run list` checked).
- Migrations, if any, applied remotely before the code, with a backup and a rollback note.
- No secret in the repo or the diff.
- The page and API answer as expected on the real host.
- The item has: the running version id, the URL, the check results, how to roll back.
