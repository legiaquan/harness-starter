"""Body of .claude/hooks/gh-comment-guard.sh (run with python3 -I; inputs in GH_CMD, GH_PREFIXES, GH_CWD).

Every GitHub text an agent posts starts with a bot prefix:
  - gh pr|issue comment|create|review|edit: --body/-b, --body-file/-F and --title/-t (attached short flags too:
    -t'x'); create needs a title and a body (no --fill), edit is checked only for the text it sets;
  - gh api POST/PATCH/PUT to a comment or review endpoint (repos/o/r/issues/<n>/comments, pulls/<n>/comments,
    pulls/<n>/reviews, issues|pulls/comments/<id>, commits/<sha>/comments, ...) and to repos/o/r/issues|pulls (create):
    the body (and title) from -f/--raw-field, -F/--field (also @file) or --input <json file>, plus comments[][body];
  - gh api graphql mutations that post text (any mutation with a body or title argument) are blocked: use gh pr|issue.
gh is found the way the shell runs it: in every segment (split at ; & | ( ) and backticks), inside bash -c '...', eval
and $( ), after quote removal (g''h) and after simple NAME=value assignments (G=gh; $G pr comment ...).
Exit 0 = allow; exit 2 = block, stderr explains why. Selftest cases: .claude/hooks/selftest.cases (gh-comment-guard.sh).
"""

import json
import os
import re
import shlex
import sys

cmd = os.environ["GH_CMD"]
prefixes = [p for p in os.environ["GH_PREFIXES"].split("\n") if p.strip()]
# The shell's working directory as the command runs: starts at GH_CWD, follows `cd`/`pushd`, is restored when a
# ( subshell ), $( ) or bash -c ends. None = unknown (cd $VAR, cd -, popd): a relative file path is then blocked.
dirs = [os.environ.get("GH_CWD") or os.getcwd()]
MARK = "\0"
norm = lambda t: t.replace("️", "")
plist = "\n  ".join(prefixes)


def block(msg):
    sys.stderr.write(
        f"BLOCKED by .claude/hooks/gh-comment-guard.sh: {msg}\nAllowed prefixes:\n  {plist}\n"
    )
    sys.exit(2)


def has_prefix(text):
    t = norm(text.lstrip())
    return any(t.startswith(norm(p)) for p in prefixes)


HEREDOC = re.compile(
    r"^\$\(\s*cat\s+<<-?\s*(['\"]?)(\w+)\1[ \t]*\n(.*?)\n[ \t]*\2[ \t]*\n?\s*\)\s*$",
    re.DOTALL,
)


def literal(value, what):
    m = HEREDOC.match(value)
    if m:
        text = m.group(3)
        # Unquoted delimiter (<<EOF): the shell expands $VAR, $(...) and `...` in the text, so the posted text is not
        # what the hook reads. Block that on the first line, where the prefix must be.
        first = text.lstrip("\n").split("\n", 1)[0]
        if not m.group(1) and ("$" in first or "`" in first):
            block(
                f"the {what} heredoc is unquoted (<<EOF), so the shell expands $ and ` in its first line: use <<'EOF'."
            )
        return text
    if ("$" in value or "`" in value) and f"'{value}'" not in cmd:
        block(
            f"cannot read the {what} ({value[:40]}...): write it literally, in a quoted heredoc, or in a --body-file."
        )
    return value


def read_file(path, what):
    if path == "-":
        block(
            f"{what} from stdin cannot be checked; write the text to a file and pass its path."
        )
    if "$" in path or "`" in path:
        block(
            f"{what} {path}: write the path literally (no $VAR), so the hook can read the file."
        )
    path = os.path.expanduser(path)
    if os.path.isabs(path):
        full = path
    elif dirs[-1] is None:
        block(
            f"{what} {path}: a relative path after a `cd` the hook cannot follow (cd $VAR, cd -, popd); use an absolute path."
        )
    else:
        full = os.path.join(dirs[-1], path)
    try:
        with open(full, encoding="utf-8") as f:
            return f.read()
    except OSError:
        block(f"{what} {path}: the file does not exist yet; write it first.")


SHELLS = {"sh", "bash", "zsh", "dash", "ksh"}
ASSIGN = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*=")
VARREF = re.compile(r"^\$\{?([A-Za-z_][A-Za-z0-9_]*)\}?$")
variables = {}


def split_segments(text):
    """Segments of a command: split at ; & | ( ) and at a backtick that opens or closes a token."""
    try:
        lex = shlex.shlex(text, posix=True, punctuation_chars=";&|()")
        lex.whitespace_split = True
        tokens = list(lex)
    except ValueError as e:
        block(f"cannot parse the command ({e}); post the text from a --body-file.")
    segs, cur = [], []
    for t in tokens:
        if t and set(t) <= set(";&|()"):
            segs.append(cur)
            cur = []
            # ( and ) open and close a subshell: a marker segment each, so a cd inside does not outlive it.
            segs.extend([MARK + c] for c in t if c in "()")
            continue
        if t.startswith("`"):
            segs.append(cur)
            cur = []
            t = t[1:]
        if t.endswith("`") and t:
            cur.append(t[:-1])
            segs.append(cur)
            cur = []
            continue
        if t:
            cur.append(t)
    segs.append(cur)
    return segs


def inner(token):
    """The command text inside $( ) and backticks of one word."""
    return token.replace("$(", " ; ").replace("`", " ; ").replace(")", " ; ")


def change_dir(seg):
    """Follow `cd [dir]` / `pushd dir` / `popd` (after NAME=value words, `builtin` or `command`)."""
    words = [t for t in seg if not ASSIGN.match(t)]
    while words and words[0] in ("builtin", "command"):
        words = words[1:]
    if not words or words[0] not in ("cd", "pushd", "popd"):
        return
    args = [w for w in words[1:] if not re.fullmatch(r"-[LPe@]+", w)]
    if words[0] == "popd" or (
        args and (args[0] == "-" or "$" in args[0] or "`" in args[0])
    ):
        dirs[-1] = None
    elif dirs[-1] is not None or (args and os.path.isabs(os.path.expanduser(args[0]))):
        target = os.path.expanduser(args[0]) if args else os.path.expanduser("~")
        dirs[-1] = os.path.normpath(os.path.join(dirs[-1] or "/", target))


def nested(text, depth):
    """A command that runs in a child shell ($( ), backticks, bash -c, eval in a subshell): its cd stays there."""
    dirs.append(dirs[-1])
    process(text, depth)
    dirs.pop()


def process(text, depth=0):
    if depth > 3:
        return
    for seg in split_segments(text):
        if seg == [MARK + "("]:
            dirs.append(dirs[-1])
            continue
        if seg == [MARK + ")"]:
            if len(dirs) > 1:
                dirs.pop()
            continue
        change_dir(seg)
        seg = [
            variables.get(VARREF.match(t).group(1), t) if VARREF.match(t) else t
            for t in seg
        ]
        words = (
            seg[1:]
            if seg and seg[0] in ("export", "declare", "local", "readonly", "typeset")
            else seg
        )
        if words and all(ASSIGN.match(t) for t in words):
            for t in words:
                name, _, value = t.partition("=")
                variables[name] = value
            continue
        call = gh_call(seg)
        if call is not None:
            group, verb, args = call
            if group == "api":
                check_api(args)
            else:
                check_pr_issue(group, verb, args)
        c0 = next((os.path.basename(t) for t in seg if not ASSIGN.match(t)), "")
        for k, t in enumerate(seg):
            if ("$(" in t or "`" in t) and not HEREDOC.match(t):
                nested(inner(t), depth + 1)
            if c0 in SHELLS and re.fullmatch(r"-[a-z]*c", t) and k + 1 < len(seg):
                nested(seg[k + 1], depth + 1)
            if c0 == "eval" and k > 0:
                process(t, depth + 1)


def gh_call(seg):
    """(group, verb, args) of the first `gh pr|issue comment|create|review` or `gh api` in a segment, else None.
    gh is matched by basename (/opt/homebrew/bin/gh, ./gh, env gh, command gh), never inside a NAME=value token
    (GH_CONFIG_DIR=~/.config/gh); flags may sit between gh, the group and the verb (gh pr -R o/r comment ...)."""
    for i, t in enumerate(seg):
        if "=" in t or os.path.basename(t) != "gh":
            continue
        words, k = [], i + 1
        while k < len(seg) and len(words) < 2:
            w = seg[k]
            if w in ("-R", "--repo"):
                k += 2
                continue
            if w.startswith("-"):
                k += 1
                continue
            words.append(w)
            k += 1
            if words == ["api"]:
                return "api", None, seg[k:]
        if (
            len(words) == 2
            and words[0] in ("pr", "issue")
            and words[1] in ("comment", "create", "review", "edit")
        ):
            return words[0], words[1], seg[k:]
    return None


def check_pr_issue(group, verb, args):
    sub = group + " " + verb
    body = title = body_file = None
    k = 0
    while k < len(args):
        a = args[k]
        val = None
        if verb == "create" and (a == "--fill" or a.startswith("--fill-")):
            block(
                f"gh {sub} {a} writes text the hook can't check: pass --title and --body, both with your bot prefix."
            )
        for short, kind in (("-b", "body"), ("-F", "file"), ("-t", "title")):
            if a.startswith(short) and len(a) > 2 and not a.startswith("--"):
                val = (kind, a[2:])
        for long_, short, kind in (
            ("--body", "-b", "body"),
            ("--body-file", "-F", "file"),
            ("--title", "-t", "title"),
        ):
            if val is None and a in (long_, short) and k + 1 < len(args):
                val = (kind, args[k + 1])
                k += 1
            elif val is None and a.startswith(long_ + "="):
                val = (kind, a[len(long_) + 1 :])
        if val:
            kind, v = val
            if kind == "body":
                body = literal(v, "body")
            elif kind == "file":
                body_file = v
            else:
                title = literal(v, "title")
        k += 1
    if body_file is not None:
        body = read_file(body_file, f"gh {sub} --body-file")
    if verb == "edit":
        # An edit may only change labels, assignees or state: check the text it sets, if any.
        for what, text in (("body", body), ("--title", title)):
            if text is not None and not has_prefix(text):
                block(
                    f"gh {sub} {what} must start with a bot prefix; it starts with: {text.lstrip()[:40]!r}"
                )
        return
    if verb == "create" and title is None:
        block(
            f"gh {sub} needs --title starting with your bot prefix (no editor, no --fill)."
        )
    if body is None:
        block(
            f"gh {sub} needs its text in --body or --body-file, starting with your bot prefix (no editor, no --fill)."
        )
    if not has_prefix(body):
        block(
            f"gh {sub} text must start with a bot prefix; it starts with: {body.lstrip()[:40]!r}"
        )
    if verb == "create" and not has_prefix(title):
        block(
            f"gh {sub} --title must start with a bot prefix; it starts with: {title[:40]!r}"
        )


API_VALUE_FLAGS = {
    "-X",
    "--method",
    "-H",
    "--header",
    "-f",
    "--raw-field",
    "-F",
    "--field",
    "--input",
    "-q",
    "--jq",
    "-t",
    "--template",
    "--hostname",
    "-p",
    "--preview",
    "--cache",
}
# Endpoints that post text: comments and reviews anywhere, issue/PR creation, and issue/PR edits (PATCH .../issues/5).
TEXT_ENDPOINT = re.compile(
    r"(^|/)(comments|reviews)(/|$)|(^|/)repos/[^/]+/[^/]+/(issues|pulls)(/\d+)?$"
)
# An issue/PR edit may change only its state or labels: its body is checked when sent, not required.
EDIT_ENDPOINT = re.compile(r"(^|/)repos/[^/]+/[^/]+/(issues|pulls)/\d+$")
GRAPHQL_TEXT = re.compile(
    r"\b(add|update)(Comment|PullRequestReview\w*|DiscussionComment)\b|\bsubmitPullRequestReview\b"
    r"|\bcreate(Issue|PullRequest)\b"
)
# Any mutation that sets a body or title posts text (updateIssueComment, updateIssue, createDiscussion, ...).
GRAPHQL_MUTATION_TEXT = re.compile(r"\bmutation\b[\s\S]*\b(body|title)\s*:")
# A full URL endpoint (https://api.github.com/graphql, https://<host>/api/v3/repos/...) is the same endpoint.
URL_PREFIX = re.compile(r"^https?://[^/]+/(api/v3/)?")


def check_api(args):
    method = endpoint = input_file = None
    fields = []  # (key, value, typed)
    k = 0
    while k < len(args):
        a = args[k]
        name, val = a, None
        if a.startswith("--") and "=" in a:
            name, val = a.split("=", 1)
        elif (
            len(a) > 2 and a[:2] in ("-X", "-f", "-F", "-H") and not a.startswith("--")
        ):
            name, val = a[:2], a[2:]
        if name in API_VALUE_FLAGS:
            if val is None:
                val = args[k + 1] if k + 1 < len(args) else ""
                k += 1
            if name in ("-X", "--method"):
                method = val.upper()
            elif name in ("-f", "--raw-field", "-F", "--field"):
                key, _, v = val.partition("=")
                fields.append((key, v, name in ("-F", "--field")))
            elif name == "--input":
                input_file = val
        elif not a.startswith("-") and endpoint is None:
            endpoint = a
        k += 1
    if endpoint is None:
        return
    if method is None:
        method = "POST" if (fields or input_file is not None) else "GET"
    if method in ("GET", "HEAD", "DELETE"):
        return
    path = URL_PREFIX.sub("", endpoint.split("?", 1)[0]).lstrip("/")
    if path == "graphql":
        # The query may come from -F query=@file or --input: read those too.
        parts = []
        for key, v, typed in fields:
            parts.append(
                read_file(v[1:], f"gh api graphql -F {key}=@")
                if typed and v.startswith("@")
                else literal(v, f"gh api graphql {key}")
            )
        if input_file is not None:
            parts.append(read_file(input_file, "gh api graphql --input"))
        text = " ".join(parts)
        if GRAPHQL_TEXT.search(text) or GRAPHQL_MUTATION_TEXT.search(text):
            block(
                "gh api graphql mutations that post text cannot be checked: use gh pr|issue comment|review|create."
            )
        return
    if not TEXT_ENDPOINT.search(path):
        return
    what = f"gh api {method} {path}"
    texts = []  # (name, text)
    for key, v, typed in fields:
        if key in ("body", "title", "comments[][body]"):
            if typed and v.startswith("@"):
                v = read_file(v[1:], f"{what} -F {key}=@")
            else:
                v = literal(v, f"{what} {key}")
            texts.append((key, v))
    if input_file is not None:
        raw = read_file(input_file, f"{what} --input")
        try:
            data = json.loads(raw)
        except ValueError:
            block(f"{what} --input {input_file} is not JSON the hook can read.")
        if isinstance(data, dict):
            for key in ("body", "title"):
                if isinstance(data.get(key), str):
                    texts.append((key, data[key]))
            for c in data.get("comments") or []:
                if isinstance(c, dict) and isinstance(c.get("body"), str):
                    texts.append(("comments[].body", c["body"]))
    if not EDIT_ENDPOINT.search(path) and not any(name == "body" for name, _ in texts):
        block(
            f"{what} needs a body starting with your bot prefix (-f body=... or --input <json file>)."
        )
    for name, text in texts:
        if not has_prefix(text):
            block(
                f"{what} {name} must start with a bot prefix; it starts with: {text.lstrip()[:40]!r}"
            )


process(cmd)
sys.exit(0)
