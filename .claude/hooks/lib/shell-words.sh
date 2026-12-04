# shellcheck shell=bash
# .claude/hooks/lib/shell-words.sh — sourced by block-dangerous.sh (not a hook itself): split a command into words and
# segments the way the shell sees them, so a check can't be dodged with quoting. Text matching only: defence in depth.
# Selftest cases: .claude/hooks/selftest.cases ("quoted", "glob", "brace", "ANSI-C", "segment").

# shell_words: read a command on stdin; print one line per word and one per segment break:
#   W<TAB>G<TAB>word   a word with an unquoted glob or brace (* ? [ {) the shell would expand
#   W<TAB>L<TAB>word   any other word, after quote removal ("server".pem -> server.pem, $'.env' -> .env)
#                      A newline inside a quoted word is printed as \002, so the word stays on one line: the reader turns
#                      it back into a newline (word="${word//$'\002'/$'\n'}") and a nested command (bash -c "a⏎b") is
#                      checked line by line.
#   S                  a segment break: unquoted ; & | (so also && ||), ( ) (so $(...) is a command), ` or a newline
# Quotes: '...' literal; "..." with \ escaping $ ` " \ and newline; $'...' with C escapes (\n \t \xHH \NNN);
# $"..." like "...". Unquoted: \x -> x, backslash-newline joins lines. Unquoted blanks and < > end a word.
# An unbalanced quote runs to the end of the command (the word is still emitted: fail closed, never dropped).
shell_words() {
  LC_ALL=C awk 'BEGIN { RS = "\001"; hex = "0123456789abcdef" }
    function emit() { if (w != "") { gsub(/\n/, "\002", w); print "W\t" (g ? "G" : "L") "\t" w } w = ""; g = 0 }
    function hexval(s,   i, v) { v = 0; s = tolower(s); for (i = 1; i <= length(s); i++) v = v * 16 + index(hex, substr(s, i, 1)) - 1; return v }
    {
      s = $0; n = length(s); q = ""; w = ""; g = 0
      for (i = 1; i <= n; i++) {
        c = substr(s, i, 1); d = substr(s, i + 1, 1)
        if (q == "\047") { if (c == "\047") q = ""; else w = w c; continue }
        if (q == "A") {
          if (c == "\047") { q = ""; continue }
          if (c != "\\" || i == n) { w = w c; continue }
          i++
          if (d == "n") w = w "\n"; else if (d == "t") w = w "\t"
          else if (d == "x") {
            h = ""; while (length(h) < 2 && index(hex, tolower(substr(s, i + 1, 1))) > 0) { i++; h = h substr(s, i, 1) }
            w = w (h == "" ? "x" : sprintf("%c", hexval(h)))
          } else if (d ~ /[0-7]/) {
            o = d; while (length(o) < 3 && substr(s, i + 1, 1) ~ /[0-7]/) { i++; o = o substr(s, i, 1) }
            v = 0; for (k = 1; k <= length(o); k++) v = v * 8 + substr(o, k, 1); w = w sprintf("%c", v)
          } else w = w d
          continue
        }
        if (q == "\"") {
          if (c == "\"") q = ""
          else if (c == "\\" && index("$`\"\\\n", d) > 0 && d != "") { i++; if (d != "\n") w = w d }
          else w = w c
          continue
        }
        if (c == "\\" && i < n) { i++; if (d != "\n") w = w d; continue }
        if (c == "$" && d == "\047") { q = "A"; i++; continue }
        if (c == "$" && d == "\"") { q = "\""; i++; continue }
        if (c == "\047" || c == "\"") { q = c; continue }
        if (c == " " || c == "\t" || c == "<" || c == ">") { emit(); continue }
        if (c == "\n" || c == ";" || c == "&" || c == "|" || c == "(" || c == ")" || c == "`") { emit(); print "S"; continue }
        if (c == "*" || c == "?" || c == "[" || c == "{") g = 1
        w = w c
      }
      emit()
    }'
}

# brace_expand <word>: one line per alternative of its {a,b,...} groups (innermost first, recursively).
brace_expand() {
  local w="$1" pre body post rest alt
  if [[ "$w" =~ ^(.*)\{([^{}]*,[^{}]*)\}(.*)$ ]]; then
    pre="${BASH_REMATCH[1]}"; body="${BASH_REMATCH[2]}"; post="${BASH_REMATCH[3]}"
    rest="$body,"
    while [[ -n "$rest" ]]; do
      alt="${rest%%,*}"; rest="${rest#*,}"
      brace_expand "$pre$alt$post"
    done
  else
    printf '%s\n' "$w"
  fi
}

# strip_heredoc_bodies: print the command without the bodies of its heredocs, so the text of a commit message or PR body
# (`git commit -F - <<'EOF'` ... "never git push origin main") is not read as a command. It fails closed: when in
# doubt a body is kept, and a kept body is checked like any other command.
#   - `<<` counts only outside quotes and comments (inside "$( ... )" it is code again) (echo "<<EOF" and `true # <<EOF` start no heredoc), found with the
#     same quote rules as shell_words, quotes spanning lines included; `<<<` is a here-string, not a heredoc.
#   - The delimiter is the whole shell word after `<<` / `<<-`, quotes and backslashes removed (<<E"O"F and <<EO\F end
#     at EOF); any quoting makes it a quoted delimiter. A line the scan can't read (no delimiter word, two heredocs on one
#     line, an unclosed quote at the end of the command) turns stripping off for the rest of the command.
#   - A body is stripped only when every command on the heredoc's line is a text consumer: cat, tee, echo, printf,
#     true, wc, head, tail, grep, sort, uniq, jq (HEREDOC_TEXT_CMDS), `git commit` / `git tag` (never with -c,
#     --exec-path, --config-env, --git-dir, a GIT_*= assignment or a `!` on the line, nor after a non-text line or a
#     write into a hooks dir: config and other gits can run code), and `gh pr|issue|api|release`. A command given by a
#     path outside the system bin dirs (./git, /tmp/x/cat) is not a text consumer. A shell or interpreter anywhere on the
#     line keeps it (`cat <<EOF | bash`, `bash -c "$(cat <<EOF`, `python3 - <<EOF`), so does a line that continues
#     (ends in | && || \), a heredoc inside $( or ` whose closing line is not all text consumers either, and a
#     $( or ` in command position (`$(cat <<EOF`, `x; \`cat <<EOF\``): its output runs as a command.
#   - A body written to a file (> f, tee f) comes back when a later line could execute it (fails closed): any shell or
#     interpreter word on the line (with wrappers, bash -c "$(cat x)", bash $(echo x)), eval, xargs, exec, a . command,
#     a copy or move of the file, a path naming it, or $VAR given it. Reading it back as text ($(cat x.md) into a
#     variable or a flag value, --body-file x.md) keeps it stripped. A target with $ or ` or in a hooks dir keeps it.
#   - An unquoted delimiter also keeps body lines with $( or a backtick (the shell runs those).
# Selftest cases: "heredoc" in .claude/hooks/selftest.cases.
strip_heredoc_bodies() {
  LC_ALL=C awk -v tc=" ${HEREDOC_TEXT_CMDS:-cat tee echo printf true wc head tail grep sort uniq jq} " '
    # textonly(s): every command in s (split at ; & | ( ) ` and $( — also inside quotes, which only splits more) is a
    # text consumer.
    function textonly(s,   n, i, p, w, nw, k, sub1) {
      if (s ~ /!/ && s ~ /(^|[^A-Za-z0-9_-])git([ \t]|$)/) return 0
      # git config from the environment (GIT_CONFIG_*, GIT_EXEC_PATH, GIT_DIR, ...) can run code like -c does; so can
      # anything an earlier line of the command did (gitdirty).
      if ((gitdirty || s ~ /(^|[^A-Za-z0-9_])GIT_[A-Za-z0-9_]*=/) && s ~ /(^|[^A-Za-z0-9_-])git([ \t]|$)/) return 0
      gsub(/\$\(/, "(", s); gsub(/\|\||&&/, ";", s)
      n = split(s, p, /[;&|(`)]/)
      for (i = 1; i <= n; i++) {
        sub(/^[ \t"\047]+/, "", p[i])
        while (p[i] ~ /^[A-Za-z_][A-Za-z0-9_]*=[^ \t]*[ \t]+/) sub(/^[A-Za-z_][A-Za-z0-9_]*=[^ \t]*[ \t]+/, "", p[i])
        if (p[i] ~ /^[A-Za-z_][A-Za-z0-9_]*=/) continue
        nw = split(p[i], w, /[ \t]+/)
        if (w[1] ~ /\// && w[1] !~ /^(\/usr|\/opt\/homebrew)?(\/local)?\/s?bin\/[^\/]+$/) return 0  # ./git, /tmp/x/cat: not the real tool
        sub(/.*\//, "", w[1]); gsub(/["\047\\]/, "", w[1])
        if (w[1] == "" || w[1] ~ /^[0-9<>]/ || index(tc, " " w[1] " ")) continue
        if (w[1] == "git") {
          sub1 = ""
          for (k = 2; k <= nw; k++) {
            if (w[k] ~ /^-c/) return 0  # -c alias.x=!sh, -c filter.x.clean=sh, core.* hooks: any config can run code
            if (w[k] ~ /^--(exec-path|config-env|git-dir|work-tree)/) return 0  # another git, config or repo (its hooks)
            if (w[k] == "-C" || w[k] == "--namespace") { k++; continue }
            if (w[k] ~ /^-/) continue
            sub1 = w[k]; break
          }
          gsub(/["\047\\]/, "", sub1)
          if (sub1 == "commit" || sub1 == "tag") continue
                    return 0
        }
        if (w[1] == "gh") {
          sub1 = ""
          for (k = 2; k <= nw; k++) { if (w[k] ~ /^-/) { if (w[k] == "-R" || w[k] == "--repo") k++; continue } sub1 = w[k]; break }
          gsub(/["\047\\]/, "", sub1)
          if (sub1 == "pr" || sub1 == "issue" || sub1 == "api" || sub1 == "release") continue
          return 0
        }
        return 0
      }
      return 1
    }
    # cmdpos(pre): the $( or ` that opens the substitution of the heredoc (innermost unclosed one in pre) stands where the
    # shell expects a command (start of a segment, after NAME=value words), so its output runs: $(cat <<EOF ...),
    # x; `cat <<EOF`, "$(cat <<EOF". x=$(cat <<EOF and echo "$(cat <<EOF are arguments.
    function cmdpos(pre,   n, i, c, sp2, stk, tk, o, b, t) {
      n = length(pre); sp2 = 0; tk = 0
      for (i = 1; i <= n; i++) {
        c = substr(pre, i, 1)
        if (c == "(") stk[++sp2] = (i > 1 && substr(pre, i - 1, 1) == "$") ? i - 1 : i
        else if (c == ")" && sp2 > 0) sp2--
        else if (c == "`") tk = tk ? 0 : i
      }
      o = (sp2 > 0) ? stk[sp2] : 0; if (tk > o) o = tk
      if (!o) return 0
      b = substr(pre, 1, o - 1); sub(/"$/, "", b)
      while (1) {
        t = b; sub(/[ \t]+$/, "", t)
        if (t != b && match(t, /[A-Za-z_][A-Za-z0-9_]*=[^ \t;&|()`]*$/) && (RSTART == 1 || substr(t, RSTART - 1, 1) ~ /[ \t;&|(`{]/)) { b = substr(t, 1, RSTART - 1); continue }
        b = t; break
      }
      return (b == "" || b ~ /[;&|(`{!]$/ || b ~ /(^|[ \t])(then|do|else|time|exec)$/)
    }
    # runs(s, t): line s may execute the file t that a body was written to. Fails closed: any shell or interpreter word
    # on the line (also behind timeout/nice/env/nohup/sudo/stdbuf, as bash -c "$(cat t)" or bash $(echo t)), eval,
    # xargs, exec, a . command, a copy/move/link of t (cp, mv, ln, install, rsync), a path in command position that names
    # t (or has a glob or $), and a command from a variable whose first argument names t. What stays text: plain reads
    # ($(cat t) as a flag value or into a variable, --body-file t, --spec-file t, commit -F t) with no shell on the line.
    function runs(s, t,   n, i, p, w, nw, k, a, c0, m, x) {
      gsub(/["\047\\]/, "", s)
      if (s ~ /(^|[^A-Za-z0-9_.-])(eval|xargs|exec|source|(ba|z|da|k|fi)?sh|python[0-9.]*|node|perl|ruby|bun|deno|php|lua)([^A-Za-z0-9_.-]|$)/) return 1
      gsub(/\$\(/, "(", s); gsub(/\|\||&&/, ";", s)
      n = split(s, p, /[;&|(`)]/)
      for (i = 1; i <= n; i++) {
        nw = split(p[i], w, /[ \t]+/); k = 1
        while (k <= nw && (w[k] == "" || w[k] ~ /^[A-Za-z_][A-Za-z0-9_]*=/ || w[k] ~ /^(sudo|env|command|nohup|time|nice|timeout|stdbuf|do|then|else|if|while|until|!|{)$/)) k++
        if (k > nw) continue
        c0 = w[k]; m = c0; sub(/.*\//, "", m)
        if (m == ".") return 1
        if (c0 ~ /^\$/) {  # a command from a variable ($SHELL x.sh): its first argument decides, not a CLI subcommand
          for (a = k + 1; a <= nw && w[a] ~ /^-/; a++) ;
          if (a <= nw) { x = w[a]; sub(/.*\//, "", x); if (x == t || w[a] ~ /[$*?[]/) return 1 }
          continue
        }
        if (c0 ~ /\// && (m == t || c0 ~ /[$*?[]/)) return 1
        if (m ~ /^(cp|mv|ln|install|rsync)$/)
          for (a = k + 1; a <= nw; a++) { x = w[a]; sub(/.*\//, "", x); if (x == t || w[a] ~ /[$*?[]/) return 1 }
      }
      return 0
    }
    function continues(s) { sub(/[ \t]+$/, "", s); return s ~ /(\||&&|\\)$/ }
    function flush() { if (buf != "") printf "%s", buf; buf = "" }
    function restore(  t) { for (t in saved) { printf "%s", saved[t]; delete saved[t] } nsaved = 0 }
    # drop(): a stripped body is kept aside; if the scan later finds the command unreadable, every stripped body comes back.
    function drop() { dropped = dropped buf; buf = "" }
    function unstrip() { restore(); if (dropped != "") printf "%s", dropped; dropped = "" }
    function target(s,   t) {
      if (match(s, /(^|[ \t])tee([ \t]+-[a-z]+)*[ \t]+[^ \t;&|<>]+/)) {
        t = substr(s, RSTART, RLENGTH); sub(/.*[ \t]/, "", t); return t
      }
      s = substr(s, 1, hpos - 1) substr(s, hend)
      if (match(s, />>?[ \t]*[^ \t;&|<>]+/)) {
        t = substr(s, RSTART, RLENGTH); sub(/^>>?[ \t]*/, "", t)
        if (t !~ /^&/ && t != "/dev/null" && t != "/dev/stderr" && t != "/dev/stdout") return t
      }
      return ""
    }
    # scan(s): walk one line with the quote state carried in qs (quote spans lines). Sets nh (unquoted << count),
    # hpos/hend (first <<: start, end of its delimiter word), delim, dq (delimiter quoted), tabs (<<-), bad (unreadable).
    function scan(s,   n, i, c, d, word, inword) {
      n = length(s); nh = 0; bad = 0; inword = 0
      for (i = 1; i <= n; i++) {
        c = substr(s, i, 1); d = substr(s, i + 1, 1)
        if (qs == "\047") { if (c == "\047") qs = ""; continue }
        if (qs == "A") { if (c == "\\") { i++; continue } if (c == "\047") qs = ""; continue }
        if (qs == "\"") {
          if (c == "\\") { i++; continue }
          if (c == "$" && d == "(") { sp++; st[sp] = qs; pd[sp] = 0; qs = ""; i++; inword = 0; continue }  # "$( ... )" is code
          if (c == "\"") qs = ""; continue
        }
        if (c == "\\") { i++; inword = 1; continue }
        if (c == "$" && d == "\047") { qs = "A"; i++; inword = 1; continue }
        if (c == "\047" || c == "\"") { qs = c; inword = 1; continue }
        if (c == "#" && !inword) return
        if (c == "(") { pd[sp]++; inword = 0; continue }
        if (c == ")") { if (pd[sp] > 0) pd[sp]--; else if (sp > 0) { qs = st[sp]; sp-- } inword = 0; continue }
        if (c == " " || c == "\t" || c == ";" || c == "&" || c == "|" || c == "`") { inword = 0; continue }
        if (c == "<" && d == "<") {
          if (substr(s, i + 2, 1) == "<") { i += 2; inword = 0; continue }  # <<< here-string
          if (i > 1 && substr(s, i - 1, 1) == "<") { bad = 1; return }
          nh++
          if (nh > 1) { bad = 1; return }
          hpos = i; i += 2; tabs = 0
          if (substr(s, i, 1) == "-") { tabs = 1; i++ }
          while (substr(s, i, 1) == " " || substr(s, i, 1) == "\t") i++
          word = ""; dq = 0
          while (i <= n) {
            c = substr(s, i, 1)
            if (c == " " || c == "\t" || index(";&|<>()`", c)) break
            if (c == "\\") { dq = 1; i++; word = word substr(s, i, 1); i++; continue }
            if (c == "\047") { dq = 1; i++; while (i <= n && substr(s, i, 1) != "\047") { word = word substr(s, i, 1); i++ } if (i > n) { bad = 1; return } i++; continue }
            if (c == "\"") { dq = 1; i++; while (i <= n && substr(s, i, 1) != "\"") { if (substr(s, i, 1) == "\\") i++; word = word substr(s, i, 1); i++ } if (i > n) { bad = 1; return } i++; continue }
            if (c == "$") { bad = 1; return }  # a delimiter built from an expansion: unknowable
            word = word c; i++
          }
          if (word == "") { bad = 1; return }
          delim = word; hend = i; i--; inword = 0
          continue
        }
        if (c == "<" || c == ">") { inword = 0; continue }
        inword = 1
      }
    }
    nostrip { print; next }
    !inhd && nsaved && !pend { for (t in saved) if (runs($0, t)) { printf "%s", saved[t]; delete saved[t] } }
    pend {
      pend = 0
      if (!textonly($0) || continues($0)) flush(); else drop()
    }
    inhd {
      line = $0; if (tabs) sub(/^\t+/, "", line)
      if (line == delim) {
        inhd = 0; print
        if (insub) pend = 1
        else if (tgt != "" && buf != "") { saved[tgt] = saved[tgt] buf; nsaved = 1; buf = "" }
        else drop()
        next
      }
      if (keep || (!dq && ($0 ~ /\$\(/ || $0 ~ /`/))) print; else buf = buf $0 "\n"
      next
    }
    {
      print
      scan($0)
      if (bad) { nostrip = 1; unstrip(); next }
      if (nh == 1) {
        pre = substr($0, 1, hpos - 1)
        opens = gsub(/\(/, "(", pre) - gsub(/\)/, ")", pre); ticks = gsub(/`/, "`", pre)
        insub = (opens > 0 || ticks % 2 == 1)
        keep = (!textonly($0) || continues($0) || (insub && cmdpos(pre)))
        tgt = target($0); gsub(/["\047]/, "", tgt)
        if (tgt ~ /(^|\/)\.?(git)?hooks\//) { keep = 1; gitdirty = 1 }  # a hook file runs on the next git commit
        sub(/.*\//, "", tgt)
        if (tgt ~ /[$`]/) keep = 1
        inhd = 1; buf = ""
      }
      if (!textonly($0)) gitdirty = 1
    }
    END { if (inhd || pend) flush(); if (qs != "" || sp > 0) unstrip() }'
}
