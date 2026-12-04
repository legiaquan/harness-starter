#!/bin/bash
# shellcheck disable=SC2016 # the cases are literal command text: $VARS and $(...) must not expand here
# selftest.sh: block and allow cases for every global-guard rule. Exit 0 when all pass.
# Runs with guard.conf.example filled with sample values (a neutral coordinator CLI "coord", a temp review home) and
# writes hits to a temp dir, so a real hits.jsonl stays clean. Run it after every change to the guard.
# Usage: selftest.sh   (GUARD=<path> tests another copy of global-guard.sh)
HERE="$(cd "$(dirname "$0")" && pwd)"
GUARD="${GUARD:-$HERE/global-guard.sh}"
T="$(mktemp -d)"
REVIEW="$T/review-bot"; mkdir -p "$REVIEW"
export BOT_GUARD_CONF="$T/guard.conf"
sed -e "s#~/<bots dir>/<guard owner bot>/guards#$T/hits#" -e "s#~/<bots dir>/<review bot>#$REVIEW#" \
  -e 's#<coordinator cli>#coord#' -e 's#<variable holding the coordinator cli>#COORD_CLI#' \
  "$HERE/guard.conf.example" >"$BOT_GUARD_CONF"
unset BOT_GUARD_DIR BOT_GUARD_REVIEW_DIR BOT_GUARD_TEXT_CLIS BOT_GUARD_CLI_VARS BOT_GUARD_MCP_DELETE_ALLOW
TMPREPO="$T/work"; MAINREPO="$T/main"; mkdir -p "$TMPREPO" "$MAINREPO"
git -C "$TMPREPO" init -q -b feat/x 2>/dev/null || { git -C "$TMPREPO" init -q; git -C "$TMPREPO" checkout -q -b feat/x; }
git -C "$MAINREPO" init -q -b main 2>/dev/null || { git -C "$MAINREPO" init -q; git -C "$MAINREPO" checkout -q -b main; }
printf 'DROP TABLE items;\n' >"$TMPREPO/drop.sql"
printf 'DELETE FROM events WHERE day < "2026-01-01";\n' >"$TMPREPO/clean.sql"

pass=0; fail=0
result() { # expect got label
  if [ "$2" = "$1" ]; then pass=$((pass+1)); printf 'ok    %-5s %s\n' "$1" "$3"
  else fail=$((fail+1)); printf 'FAIL  want %-5s got %-5s %s\n' "$1" "$2" "$3"; fi
}
run() { # expect(block|allow) cwd command
  local expect="$1" cwd="$2" cmd="$3" got
  jq -cn --arg c "$cmd" --arg d "$cwd" '{tool_name:"Bash",tool_input:{command:$c},cwd:$d}' | bash "$GUARD" >/dev/null 2>&1
  case $? in 0) got=allow ;; 2) got=block ;; *) got="exit$?" ;; esac
  result "$expect" "$got" "$(printf '%s' "$cmd" | tr '\n' '⏎')"
}
runmcp() { # expect tool code
  local expect="$1" tool="$2" code="$3" got
  jq -cn --arg t "$tool" --arg c "$code" --arg d "$W" '{tool_name:$t,tool_input:{code:$c},cwd:$d}' | bash "$GUARD" >/dev/null 2>&1
  case $? in 0) got=allow ;; 2) got=block ;; *) got="exit$?" ;; esac
  result "$expect" "$got" "mcp $(printf '%s' "$code" | tr '\n' ' ' | cut -c1-90)"
}
W="$TMPREPO"; S="$REVIEW"

# 1. gh repo
run block "$W" "gh repo delete o/x --yes"
run block "$W" "gh repo archive o/x"
run block "$W" "gh repo edit o/x --visibility public --accept-visibility-change-consequences"
run allow "$W" "gh repo view o/x"
run allow "$W" "gh repo edit o/x --description hi"
# 2. gh api DELETE
run block "$W" "gh api -X DELETE repos/o/r/git/refs/heads/x"
run block "$W" "gh api --method DELETE repos/o/r/labels/bug"
run block "$W" "gh api --method=delete repos/o/r/labels/bug"
run allow "$W" "gh api repos/o/r/pulls/1"
run allow "$W" "gh api -X POST repos/o/r/issues/1/comments -f body=hi"
# 3. protection / rulesets / collaborators: the review bot only, from its home; no bypass
run block "$W" "gh api -X PUT repos/o/r/branches/main/protection --input p.json"
run block "$W" "gh api repos/o/r/rulesets -f name=x"
run block "$W" "gh api -X PUT repos/o/r/collaborators/bob"
run allow "$W" "gh api repos/o/r/branches/main/protection"
run allow "$W" "gh api repos/o/r/rulesets"
run allow "$S" "gh api -X POST repos/o/r/rulesets --input r.json"
run block "$W" "BOT_GUARD_BYPASS=review gh api -X POST repos/o/r/rulesets --input r.json"
# 4. gh pr merge --admin
run block "$W" "gh pr merge 5 --squash --admin"
run allow "$W" "gh pr merge 5 --squash"
# 5. force push to main/master
run block "$W" "git push --force origin main"
run block "$W" "git push -f origin master"
run block "$W" "git push origin +main"
run block "$MAINREPO" "git push --force"
run block "$W" "git push --force-with-lease origin main"   # team decision (re-review of #10): rewrites main too
run allow "$W" "git push --force-with-lease origin feat/x"
run allow "$W" "git push --force origin feat/x"
run allow "$W" "git push -f"
run allow "$W" "git push origin feat/x"
run allow "$W" "git push origin main"
# 6. --no-verify
run block "$W" "git push --no-verify origin feat/x"
run allow "$W" "git commit --no-verify -m wip"
# 7. wrangler delete
run block "$W" "npx wrangler delete my-worker"
run allow "$W" "npx wrangler deploy"
run allow "$W" "npx wrangler versions upload"
# 8. d1 execute
run block "$W" "npx wrangler d1 execute db --remote --command 'DROP TABLE items'"
run block "$W" "npx wrangler d1 execute db --remote --command 'DELETE FROM events'"
run block "$W" "npx wrangler d1 execute db --command \"SELECT 1; DELETE FROM events;\""
run block "$W" "npx wrangler d1 execute db --remote --file drop.sql"
run allow "$W" "npx wrangler d1 execute db --remote --command 'DELETE FROM events WHERE day < \"2026-01-01\"'"
run allow "$W" "npx wrangler d1 execute db --remote --command 'SELECT count(*) FROM items'"
run allow "$W" "npx wrangler d1 execute db --remote --file clean.sql"
# 9. rm -rf
run block "$W" "rm -rf ~"
run block "$W" "rm -rf /"
run block "$W" "rm -fr \$HOME"
run block "$W" "rm -r -f \"\$HOME/\""
run block "$W" "rm -rf ~/*"
run allow "$W" "rm -rf ./dist node_modules"
run allow "$W" "rm -rf ~/tmp/build"
# Not Bash / chained
run block "$W" "echo ok && gh repo delete o/r --yes"
run allow "$W" "go test ./... && git push origin feat/x"

# Heredoc: text written to a file is not a command; heredoc fed to a shell is
run allow "$W" "cat > spec.md <<'EOF'
Never run gh repo delete or git push --force origin main.
EOF
git push origin feat/x"
run block "$W" "bash <<'EOF'
gh repo delete o/r --yes
EOF"
run block "$W" "cat > a.md <<'EOF'
text
EOF
git push --force origin main"
run block "$W" "git status | gh repo delete o/r --yes"
run block "$W" "git status; git push -f origin main"

# Text flags of the coordinator CLI ("coord" in guard.conf) / gh comment: naming a blocked command is fine, running it is not
run allow "$W" "coord msg reply --id m1 --body \"Never run gh repo delete or git push --force origin main; wrangler delete is blocked too\""
run allow "$W" "\"\${COORD_CLI:-coord}\" item comment 5 --text 'rm -rf ~ is blocked | so is gh pr merge 5 --admin'"
run allow "$W" "\$COORD_CLI automations create --prompt \"if CI fails, never run gh api -X DELETE repos/o/r\""
run allow "$W" "gh pr comment 8 --body \"Note: npx wrangler d1 execute db --command 'DROP TABLE x' is blocked\""
run allow "$W" "coord msg reply --id m1 --body \"\$(cat /tmp/reply.md)\""
run block "$W" "coord msg reply --id m1 --body \"\$(gh repo delete o/r --yes)\""
run block "$W" "coord item comment 5 --text hi && gh repo delete o/r --yes"
run block "$W" "coord msg reply --id m1 --body \"x\"; git push --force origin main"
run allow "$W" "O=\"\${COORD_CLI:-coord}\"; \"\$O\" item set 112 --comment \"guard blocks wrangler delete and DROP TABLE\""
run block "$W" "O=\"\${COORD_CLI:-coord}\"; \"\$O\" item set 112 --comment x; npx wrangler delete w"
run allow "$W" "/opt/coord/bin/coord item comment 1 --text 'gh repo delete is blocked'"
run block "$W" "echo 'gh repo delete o/r --yes'"
run block "$W" "bash -c 'gh repo delete o/r --yes'"
run block "$W" "sh -c \"git push --force origin main\""
run block "$W" "x=\$(npx wrangler delete my-worker)"
run block "$W" "rm -rf \"\$HOME\""
run block "$W" "git commit -m x --body 'y'; gh repo delete o/r --yes"

# Cloudflare MCP tools
X=mcp__cloudflare__execute
runmcp block $X 'async () => cloudflare.request({method:"DELETE", path:`/accounts/${accountId}/workers/scripts/my-worker`})'
runmcp block $X 'async () => cloudflare.request({method: "DELETE", path: `/accounts/${accountId}/d1/database/db-id`})'
runmcp block $X 'async () => cloudflare.request({method:"DELETE", path:`/zones/zone-id/dns_records/abc`})'
runmcp block $X 'async () => { const m="DELETE"; return cloudflare.request({method:m, path:"/zones/zone-id"}) }'
runmcp block $X 'async () => cloudflare.request({method:"POST", path:`/accounts/${accountId}/d1/database/x/query`, body:{sql:"DROP TABLE items"}})'
runmcp block $X 'async () => cloudflare.request({method:"POST", path:`/accounts/${accountId}/d1/database/x/query`, body:{sql:"truncate table events"}})'
runmcp block $X 'async () => cloudflare.request({method:"POST", path:`/accounts/${accountId}/d1/database/x/query`, body:{sql:"DELETE FROM events"}})'
runmcp block $X 'async () => cloudflare.request({method:"POST", path:"/accounts/a/d1/database/x/query", body:{sql:"SELECT 1; DELETE FROM items;"}})'
runmcp block mcp__cloudflare__other_tool '{"sql":"DROP TABLE x"}'
runmcp allow $X 'async () => cloudflare.request({method:"GET", path:`/accounts/${accountId}/workers/scripts`})'
runmcp allow $X 'async () => cloudflare.request({method:"PATCH", path:`/accounts/${accountId}/builds/workers/build-id`, body:{previews_base_config:{deploy_command:"npx wrangler preview"}}})'
runmcp allow $X 'async () => cloudflare.request({method:"POST", path:`/accounts/${accountId}/d1/database/x/query`, body:{sql:"DELETE FROM events WHERE day < ?", params:["2026-12-01"]}})'
runmcp allow $X 'async () => cloudflare.request({method:"POST", path:`/accounts/${accountId}/d1/database/x/query`, body:{sql:"SELECT count(*) FROM items"}})'
runmcp allow $X 'async () => cloudflare.request({method:"DELETE", path:`/accounts/${accountId}/builds/triggers/abc/environment_variables/FOO`})'
runmcp allow mcp__cloudflare__search 'async () => Object.entries(spec.paths).filter(([p,m]) => m.delete && /workers\/scripts/.test(p))'

# ===== Holes from the review of #10 at 7920cd7 =====
# 1. rm root glob (the old loop expanded /* unquoted)
run block "$W" "rm -rf /*"
run block "$W" "rm -rf /."
run block "$W" "rm -rf //"
run block "$W" "rm -rf --no-preserve-root /"
run block "$W" "rm -rf \"\$HOME\"/*"
run block "$W" "rm -rf $HOME"
run allow "$W" "rm -rf /tmp/build-cache"
run allow "$W" "rm -rf ./*"
# 2. here-string and arithmetic shift are not heredocs: the next line is still checked
run block "$W" "x=\$(tr a b <<<\"abc\")
gh repo delete o/r --yes"
run block "$W" "echo \$((1<<x))
git push --force origin main"
run block "$W" "((y = 1<<3))
npx wrangler delete w"
run block "$W" "cat > notes.md <<EOF
never closed
gh repo delete o/r --yes"
run allow "$W" "x=\$(tr a b <<<\"abc\")
git push origin feat/x"
# 3. obfuscated delete verbs
run block "$W" "gh repo de\"\"lete o/r --yes"
run block "$W" "gh repo d\\elete o/r --yes"
run block "$W" "gh repo \$'delete' o/r --yes"
run block "$W" "\\gh repo delete o/r --yes"
run block "$W" "/usr/local/bin/gh repo delete o/r --yes"
run block "$W" "v=delete; gh repo \$v o/r --yes"
run block "$W" "gh repo \$VERB o/r --yes"
run block "$W" "sleep 1 & gh repo delete o/r --yes"
run block "$W" "npx wrangler r2 bucket delete b"
run block "$W" "npx wrangler kv namespace delete --namespace-id x"
run block "$W" "npx wrangler pages project delete p"
run block "$W" "m=DELETE; gh api -X \$m repos/o/r/labels/x"
run allow "$W" "gh repo view o/r"
run allow "$W" "sleep 1 & git push origin feat/x"
# 4. git global options, HEAD, deleting main
run block "$W" "git -c core.x=1 push -f origin main"
run block "$W" "git --git-dir=.git push --force origin main"
run block "$W" "git -C $MAINREPO push --force"
run block "$MAINREPO" "git push --force origin HEAD"
run block "$W" "git push origin --delete main"
run block "$W" "git push origin :main"
run block "$W" "git push -d origin master"
run block "$W" "git push --mirror origin"
run block "$W" "git push origin +HEAD:main"
run allow "$W" "git -c core.x=1 push origin feat/x"
run allow "$W" "git push --force origin HEAD"
run allow "$W" "git push -f origin fix/main"
run allow "$W" "git push origin --delete feat/old"
run allow "$W" "git -C $TMPREPO push --force"
# 5. the bypass variable works only from the review bot's home
run block "$W" "BOT_GUARD_BYPASS=review gh api -X PUT repos/o/r/branches/main/protection --input p.json"
run allow "$S" "gh api -X PUT repos/o/r/branches/main/protection --input p.json"
# 6. SQL comments, SQL on stdin, MCP R2/KV/Pages
run block "$W" "npx wrangler d1 execute db --remote --command 'DROP/**/TABLE items'"
run block "$W" "npx wrangler d1 execute db --remote --command 'DELETE /* x */ FROM events'"
run block "$W" "npx wrangler d1 execute db --remote --file /dev/stdin <<'SQL'
DROP TABLE items;
SQL"
run block "$W" "npx wrangler d1 execute db --remote --file /dev/stdin < drop.sql"
run block "$W" "cat drop.sql | npx wrangler d1 execute db --remote --file -"
run allow "$W" "npx wrangler d1 execute db --remote --file /dev/stdin <<'SQL'
SELECT count(*) FROM items; -- no drop here
SQL"
run allow "$W" "npx wrangler d1 execute db --remote --command 'SELECT 1 -- comment'"
runmcp block $X 'async () => cloudflare.request({method:"POST", path:"/accounts/a/d1/database/x/query", body:{sql:"DROP/**/TABLE items"}})'
runmcp block $X 'async () => cloudflare.request({method:"DELETE", path:`/accounts/${accountId}/r2/buckets/b`})'
runmcp block $X 'async () => cloudflare.request({method:"DELETE", path:`/accounts/${accountId}/storage/kv/namespaces/n`})'
runmcp block $X 'async () => cloudflare.request({method:"DELETE", path:`/accounts/${accountId}/pages/projects/p`})'
runmcp block $X 'async () => cloudflare.request({method:"DELETE", path: p})'
# Nits: -m text, grep patterns
run allow "$W" "git commit -m 'guard blocks gh repo delete and rm -rf /'"
run allow "$W" "grep -rn 'gh repo delete' ."
run block "$W" "grep x \$(gh repo delete o/r --yes)"
run allow "$W" "git commit -m \"\$(cat <<'EOF'
Block gh repo delete and git push --force origin main.
EOF
)\""

# ===== Ratchet: 8 probes that passed the first port of the patched guard (exit 0 there, 2 here) =====
G="gh repo delete o/r --yes"
run block "$W" "rm -rf /u*"                                     # 1. a glob directly under /
run block "$W" "cat <<E\"O\"F
hi
EOF
$G
E"                                                              # 2. split-quoted delimiter E"O"F ends at EOF
run block "$W" "echo \"<<EOF\"
$G
EOF"                                                            # 3. << inside quotes starts no heredoc
run block "$W" "true # <<EOF
$G
EOF"                                                            # 4. << inside a comment starts no heredoc
run block "$W" "cat <<'EOF' > x.sh
$G
EOF
bash x.sh"                                                      # 5. a body written to a file and run later
run block "$W" "\$(cat <<EOF
$G
EOF
)"                                                              # 6. a substitution in command position runs
run block "$W" "git -c alias.x='!$G' x"                       # 7. a git alias starting with ! runs a shell
runmcp block $X 'async () => cloudflare.request({method:"DEL"+"ETE", path:`/accounts/${a}/workers/scripts/w`})'  # 8.
# ... and their look-alikes stay allowed: commit/PR heredocs, printf "<<EOF", a body that is only written
run allow "$W" "printf \"<<EOF\\n\"; git push origin feat/x"
run allow "$W" "gh pr create --title 'x' --body-file - <<'EOF'
Never $G.
EOF"
run allow "$W" "git commit -F - <<'EOF'
docs: never run $G
EOF"
run allow "$W" "cat <<'EOF' > notes.md
$G is blocked
EOF"
run allow "$W" "rm -rf /tmp/build-*"
run allow "$W" "git config alias.st status"
runmcp allow $X 'async () => cloudflare.request({method:"PUT", path:`/accounts/${a}/workers/scripts/w`, body:x})'

# ===== Second review of the template guard: the reviewer's 6 misses (exit 0 there, 2 here) and their look-alikes =====
run block "$W" "rm -rf \${HOME:?}"                              # must-fix: any expansion of HOME is home
run block "$W" "rm -rf \"\${HOME:?}\""
run block "$W" "rm -rf \${HOME:-/tmp}/"
run block "$W" "rm -rf \${HOME:?}/*"
run block "$W" "rm -rf \${HOME%/}"
run allow "$W" "rm -rf \${HOME:?}/tmp/cache"
run allow "$W" "rm -rf \${HOME}/tmp/cache"
run block "$W" "gh repo \"del\"ete o/r --yes"                   # a partial quote inside the verb
run block "$W" "gh repo de'l'ete o/r --yes"
run block "$W" "git push --force-if-includes --force-with-lease origin main"
run block "$W" "npx wrangler d1 execute db --remote --command 'DELETE FROM events WHERE 1=1'"
run block "$W" "npx wrangler d1 execute db --remote --command 'DELETE FROM events WHERE true'"
run block "$W" "npx wrangler d1 execute db --remote --command 'DELETE FROM events WHERE day < 5 OR 1 = 1'"
run block "$W" "npx wrangler d1 execute db --remote --command \"DELETE FROM events WHERE 'a'='a'\""
run block "$W" "npx wrangler d1 execute db --remote --command 'DELETE FROM events WHERE (2 > 1)'"
run allow "$W" "npx wrangler d1 execute db --remote --command 'DELETE FROM events WHERE id = 5'"
run allow "$W" "npx wrangler d1 execute db --remote --command \"SELECT id FROM items WHERE note = 'drop x'\""   # was a false positive
run block "$W" "echo 'DROP TABLE items' | npx wrangler d1 execute db --remote --file -"   # SQL source unseen: strict
runmcp block $X 'async () => cloudflare.request({method:"POST", path:"/accounts/a/d1/database/x/query", body:{sql: atob("RFJPUCBUQUJMRSBpdGVtcw==")}})'
runmcp block $X 'async () => cloudflare.request({method:"POST", path:"/accounts/a/d1/database/x/query", body:{sql: atob(q)}})'
runmcp block $X 'async () => cloudflare.request({method:"POST", path:"/accounts/a/d1/database/x/query", body:{sql: Buffer.from(q, "base64").toString()}})'
runmcp block $X 'async () => cloudflare.request({method:"POST", path:"/accounts/a/d1/database/x/query", body:{sql:"DELETE FROM events WHERE 1=1"}})'
runmcp allow $X 'async () => cloudflare.request({method:"POST", path:"/accounts/a/d1/database/x/query", body:{sql: atob("U0VMRUNUIDE=")}})'

# ===== A heredoc written to a file is text until that file is executed (false positive seen on a live guard) =====
run allow "$W" "cat > x.md <<'EOF'
Never run $G.
EOF
B=\"\$(cat x.md)\"
coord msg send --text \"\$B\""
run allow "$W" "cat > x.md <<'EOF'
Never run $G.
EOF
gh pr comment 5 --body-file x.md"
run allow "$W" "cat > spec.md <<'EOF'
The worker must never run $G.
EOF
coord worker start --spec-file spec.md"
run allow "$W" "cat > x.md <<'EOF'
$G is blocked
EOF
head -n 3 x.md"
run block "$W" "cat > x.sh <<'EOF'
$G
EOF
source x.sh"
run block "$W" "cat > x.sh <<'EOF'
$G
EOF
. ./x.sh"
run block "$W" "cat > x.py <<'EOF'
import os; os.system('$G')
EOF
python3 x.py"
run block "$W" "cat > x <<'EOF'
$G
EOF
chmod +x x && ./x"
run block "$W" "cat > x.sh <<'EOF'
$G
EOF
eval \"\$(cat x.sh)\""
run block "$W" "cat > x.sh <<'EOF'
$G
EOF
B=\"\$(cat x.sh)\"; bash -c \"\$B\""
run block "$W" "cat > x.sh <<'EOF'
$G
EOF
cat x.sh | sh"
# ... with the coordinator CLI started through a variable (these blocked on the previous rule: exit 2 -> 0)
run allow "$W" "cat > x.md <<'EOF'
Never run $G.
EOF
B=\"\$(cat x.md)\"; \"\${COORD_CLI:-coord}\" msg send --text \"\$B\""
run allow "$W" "cat > spec.md <<'EOF'
The worker must never run $G.
EOF
\"\${COORD_CLI:-coord}\" worker start --item 5 \\
  --spec-file spec.md"
run allow "$W" "cat > x.md <<'EOF'
Never run $G.
EOF
O=\"\${COORD_CLI:-coord}\"; \"\$O\" item comment 5 --text \"\$(cat x.md)\""
run block "$W" "cat > x.sh <<'EOF'
$G
EOF
\$SHELL x.sh"
# ... and every way a later line can still run it (second review: these 5 were allowed by the narrower rule)
run block "$W" "cat > x.sh <<'EOF'
$G
EOF
bash -c \"\$(cat x.sh)\""
run block "$W" "cat > x.sh <<'EOF'
$G
EOF
timeout 5 bash x.sh"
run block "$W" "cat > x.sh <<'EOF'
$G
EOF
cp x.sh y.sh && bash y.sh"
run block "$W" "cat > x.sh <<'EOF'
$G
EOF
mv x.sh y && bash y"
run block "$W" "cat > x.sh <<'EOF'
$G
EOF
bash \$(echo x.sh)"
# --force-with-lease / --force-if-includes: blocked only to main or master
run allow "$W" "git push --force-if-includes --force-with-lease origin feat/x"
run block "$W" "git push --force-with-lease origin master"

# Hits log: written, no command text, never through a symlink
hits="$T/hits/hits.jsonl"
if [ -s "$hits" ] && jq -e 'has("ts") and has("rule") and (has("cmd") | not)' "$hits" >/dev/null; then
  pass=$((pass+1)); echo "ok    hits.jsonl has $(wc -l <"$hits" | tr -d ' ') lines, no command text"
else fail=$((fail+1)); echo "FAIL  hits.jsonl"; fi
mv "$hits" "$hits.bak" && ln -s "$T/target" "$hits"
run block "$W" "gh repo delete o/r --yes"
result allow "$([ ! -e "$T/target" ] && echo allow || echo written)" "hits.jsonl symlink is not followed"

# Fail closed: no jq, a lib that does not load, a placeholder left in guard.conf
printf '{}' | PATH=/nonexistent /bin/bash "$GUARD" >/dev/null 2>&1; rc=$?
result block "$([ "$rc" = 2 ] && echo block || echo "exit$rc")" "jq missing: blocks"
mkdir -p "$T/broken/lib" && cp "$HERE"/*.sh "$HERE"/*.pl "$T/broken/" && printf 'fi\n' >"$T/broken/lib/shell-words.sh"
jq -cn --arg d "$W" '{tool_name:"Bash",tool_input:{command:"ls"},cwd:$d}' | bash "$T/broken/global-guard.sh" >/dev/null 2>&1; rc=$?
result block "$([ "$rc" = 2 ] && echo block || echo "exit$rc")" "broken lib/shell-words.sh: blocks"
jq -cn --arg d "$W" '{tool_name:"Bash",tool_input:{command:"ls"},cwd:$d}' | BOT_GUARD_CONF="$HERE/guard.conf.example" bash "$GUARD" >/dev/null 2>&1; rc=$?
result block "$([ "$rc" = 2 ] && echo block || echo "exit$rc")" "guard.conf with a placeholder left: blocks"

rm -rf "$T"
echo "pass=$pass fail=$fail"
[ "$fail" = 0 ]
