# shellcheck shell=bash
# .claude/hooks/lib/shell-words.sh — sourced by block-dangerous.sh (not a hook itself): split a command into words and
# segments the way the shell sees them, so a check can't be dodged with quoting. Text matching only: defence in depth.
# Selftest cases: .claude/hooks/selftest.cases ("quoted", "glob", "brace", "ANSI-C", "segment").

# shell_words: read a command on stdin; print one line per word and one per segment break:
#   W<TAB>G<TAB>word   a word with an unquoted glob or brace (* ? [ {) the shell would expand
#   W<TAB>L<TAB>word   any other word, after quote removal ("server".pem -> server.pem, $'.env' -> .env)
#   S                  a segment break: unquoted ; & | (so also && ||) or a newline
# Quotes: '...' literal; "..." with \ escaping $ ` " \ and newline; $'...' with C escapes (\n \t \xHH \NNN);
# $"..." like "...". Unquoted: \x -> x, backslash-newline joins lines. Unquoted blanks and < > ( ) end a word.
# An unbalanced quote runs to the end of the command (the word is still emitted: fail closed, never dropped).
shell_words() {
  LC_ALL=C awk 'BEGIN { RS = "\001"; hex = "0123456789abcdef" }
    function emit() { if (w != "") print "W\t" (g ? "G" : "L") "\t" w; w = ""; g = 0 }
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
        if (c == " " || c == "\t" || c == "<" || c == ">" || c == "(" || c == ")") { emit(); continue }
        if (c == "\n" || c == ";" || c == "&" || c == "|") { emit(); print "S"; continue }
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
