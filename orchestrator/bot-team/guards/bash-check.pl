#!/usr/bin/perl
# bash-check.pl: the Bash rules of global-guard.sh. Reads the command on stdin, with heredoc bodies that only text
# consumers read already removed by global-guard.sh (lib/shell-words.sh). GUARD_CWD is the directory it runs in.
# Prints "LOG<TAB>rule<TAB>action" lines and at most one "BLOCK<TAB>rule<TAB>reason" line. Errs toward blocking:
# anything that can't be read safely is checked.
# Config (environment, from guard.conf): BOT_GUARD_REVIEW_DIR (the review bot's home: the only place protection,
# rulesets and collaborators may be written from), BOT_GUARD_TEXT_CLIS (the coordinator CLI's command names: their
# message flags are text), BOT_GUARD_CLI_VARS (variables that hold that CLI's name).
use strict; use warnings;
local $/; my $raw = <STDIN>; $raw = '' unless defined $raw;
my $cwd  = $ENV{GUARD_CWD} || '.';
my $home = $ENV{HOME} || '';
my $review = $ENV{BOT_GUARD_REVIEW_DIR} // '';
$review =~ s{/+$}{};

sub block { print "BLOCK\t$_[0]\t$_[1]\n"; exit 0 }
sub logh  { print "LOG\t$_[0]\t$_[1]\n" }

my $is_review = ($review ne '' && ($cwd eq $review || index($cwd, "$review/") == 0));

my $cmd = $raw;
$cmd =~ s/\\\n/ /g;                       # line continuations

# ---- 1. Heredocs: done by global-guard.sh (strip_heredoc_bodies in lib/shell-words.sh, the same code as the repo
# harness's bash guard). A body stays in the command whenever a shell, wrangler or anything but a text consumer reads
# it, when it is written to a file that runs later, and when the scan can't read the line (quotes, comments).

# ---- 2. Text flags of messages ---------------------------------------------------------------
# The coordinator CLI (also via a variable set to it), gh pr/issue comment, git commit/tag -m: the flag values are
# messages. Command substitutions inside them run, so they are kept as commands.
{
  my @clis = grep { length } split /\s+/, ($ENV{BOT_GUARD_TEXT_CLIS} // '');
  my @vars = grep { length } split /\s+/, ($ENV{BOT_GUARD_CLI_VARS} // '');
  my $team = qr/(?!)/;
  if (@clis) {
    my $names = join '|', map { quotemeta } @clis;
    my $cv = @vars ? join('|', map { quotemeta } @vars) : '(?!)';
    while ($cmd =~ /(?:^|[\s;&|(])([A-Za-z_]\w*)=["']?(?:\$\{(?:$cv)(?::-(?:$names))?\}|\$(?:$cv)|(?:$names))["']?(?=[\s;&|)]|$)/g) { push @vars, $1 }
    my $v = @vars ? join('|', map { quotemeta } @vars) : '(?!)';
    $team = qr/(?:^|[\s;&|(])(?:"?\$\{(?:$v)(?::-(?:$names))?\}"?|"?\$(?:$v)"?|(?:\S*\/)?(?:$names))\s/;
  }
  my $ghc  = qr/(?:^|[\s;&|(])gh\s+(?:pr|issue)\s+(?:comment|create|edit|review)\s/;
  my $gitm = qr/(?:^|[\s;&|(])git\s+(?:commit|tag|merge|notes)\b/;
  sub keep_subs {
    my ($val) = @_; my @in;
    while ($val =~ /\$\(((?:[^()]++|\((?:[^()]++|(?-1))*\))*)\)/g) { push @in, $1 }
    while ($val =~ /`([^`]*)`/g) { push @in, $1 }
    return '"TEXT"' unless @in;
    return '"TEXT" ; ' . join(' ; ', @in) . ' ; ';
  }
  my $val = qr/("(?:[^"\\]|\\.)*"|'[^']*'|\$'(?:[^'\\]|\\.)*'|[^\s;&|]+)/;
  if ($cmd =~ $team || $cmd =~ $ghc) {
    my $flags = qr/--(?:body|text|comment|note|prompt|subject|ask|option|title|description|message|reason)/;
    $cmd =~ s{($flags)(=|[ \t]+)$val}{$1 . $2 . keep_subs($3)}ge;
  }
  if ($cmd =~ $gitm) {
    $cmd =~ s{(\s(?:-m|--message))(=|[ \t]+)$val}{$1 . $2 . keep_subs($3)}ge;
  }
}

# ---- 3. Normalize obfuscation ----------------------------------------------------------------
my $n = $cmd;
$n =~ s/\$'/'/g;                          # $'...' quoting
$n =~ s/''|""//g;                         # empty quotes: de""lete
$n =~ s/\\(.)/$1/g;                       # backslashes: d\elete, \gh
$n =~ s/(?<=[\w.\/-])["']+(?=[\w.\/-])//g;    # quotes inside a word: "del"ete, de'l'ete
# A git alias that starts with ! runs a shell command: -c alias.x='!gh repo delete ...' x, git config alias.x '!...'.
$n =~ s/(\balias\.[\w.-]+(?:=|\s+))(["']?)!/$1$2 ; /gi;
# Variables assigned in the same command are substituted: v=delete; gh repo $v
{
  my %var;
  while ($n =~ /(?:^|[\s;&|(])([A-Za-z_]\w*)=(?:'([^']*)'|"([^"]*)"|([^\s;&|()]*))/g) {
    $var{$1} = defined $2 ? $2 : defined $3 ? $3 : $4;
  }
  for my $k (keys %var) {
    next if $k eq 'HOME';
    my $val = $var{$k};
    $n =~ s/\$\{\Q$k\E\}|\$\Q$k\E(?![\w])/$val/g;
  }
}

# ---- 4. SQL through wrangler d1 execute ------------------------------------------------------
# The SQL is read from --command values, --file contents (also through < and cat) and heredoc bodies. String literals
# in that SQL are text ('drop x' is not a DROP). When the SQL can't be seen (stdin from a pipe, a command substitution,
# no readable source), the whole command is checked as SQL, literals included: errs toward blocking.
sub sql_clean { my ($s) = @_; $s = lc $s; $s =~ s{/\*.*?\*/}{ }gs; $s =~ s{(?:^|(?<=\s))--(?=\s)[^\n]*}{ }g; $s =~ s/\s+/ /g; return $s }
sub sql_strings { my ($s) = @_; $s =~ s/'(?:[^']|'')*'/''/g; return $s }
# always_true(where clause): 1, true, not 0, x = x, 1 <> 2, 2 > 1 ..., in the whole clause or in one OR branch.
sub always_true {
  my ($w) = @_;
  for my $b (split /\bor\b/, $w) {
    (my $t = $b) =~ s/[()]/ /g; $t =~ s/^\s+|\s+$//g;
    return 1 if $t =~ /^(?:1|true|not\s+(?:0|false))$/;
    return 1 if $t =~ /^(\S+)\s*(?:=|==|is)\s*(\S+)$/ && $1 eq $2;
    if ($t =~ /^(-?\d+)\s*(<>|!=|>=|<=|>|<)\s*(-?\d+)$/) {
      my ($a, $op, $c) = ($1, $2, $3);
      return 1 if ($op =~ /^(?:<>|!=)$/ && $a != $c) || ($op eq '>' && $a > $c) || ($op eq '<' && $a < $c)
        || ($op eq '>=' && $a >= $c) || ($op eq '<=' && $a <= $c);
    }
  }
  return 0;
}
sub sql_check {
  my ($s, $where) = @_;
  block('d1-destructive', "$where with DROP") if $s =~ /\bdrop\b/;
  block('d1-destructive', "$where with TRUNCATE") if $s =~ /\btruncate\b/;
  for my $st (split /;/, $s) {
    next unless $st =~ /\bdelete\s+from\b/;
    block('d1-destructive', "$where with DELETE FROM and no WHERE") unless $st =~ /\bwhere\b(.*)$/s;
    block('d1-destructive', "$where with DELETE FROM and an always-true WHERE") if always_true($1);
  }
}
if ($n =~ /wrangler\s+(?:\S+\s+)*?d1\s+(?:\S+\s+)*?execute/i) {
  my (@sql, @files);
  my $unknown = 0;
  while ($n =~ /--command(?:=|\s+)("(?:[^"\\]|\\.)*"|'[^']*'|[^\s;&|]+)/g) {
    my $v = $1; $v =~ s/^"(.*)"$/$1/s or $v =~ s/^'(.*)'$/$1/s;
    $unknown = 1 if $v =~ /\$\(|`/;
    push @sql, $v;
  }
  while ($n =~ /--file(?:=|\s+)["']?([^"'\s;&|]+)/g) { push @files, $1 }
  my $stdin = grep { $_ eq '-' || $_ eq '/dev/stdin' || $_ eq '/dev/fd/0' } @files;
  my $heredoc = ($n =~ /<<-?\s*["']?[A-Za-z_]/ && $n =~ /\n/);
  push @sql, join("\n", (split /\n/, $n)[1 .. scalar(split /\n/, $n) - 1]) if $heredoc;
  if ($stdin || $unknown || $n =~ /<\s*[^<\s]/) {
    while ($n =~ /(?<![<\d])<\s*["']?([^"'\s;&|<>]+)/g) { push @files, $1 }
    while ($n =~ /\bcat\s+["']?([^"'\s;&|<>]+)/g) { push @files, $1 }
  }
  my $read = 0;
  for my $f (@files) {
    next if $f eq '-' || $f =~ m{^/dev/};
    my $p = $f =~ m{^/} ? $f : "$cwd/$f";
    if (open my $fh, '<', $p) { local $/; push @sql, (<$fh> // ''); close $fh; $read = 1 }
  }
  $unknown = 1 if ($stdin && !$heredoc && !$read) || !@sql;
  sql_check(sql_strings(sql_clean($_)), 'wrangler d1 execute') for @sql;
  sql_check(sql_clean($n), 'wrangler d1 execute') if $unknown;
}

# ---- 5. Per simple command ---------------------------------------------------------------------
my @segs = split /&&|\|\||;|\||&|\n/, $n;
for my $seg (@segs) {
  my $hasSub = ($seg =~ /\$\(|`/);
  (my $s = " $seg ") =~ tr/"'`()/     /;
  $s =~ s/\s+/ /g;
  $s =~ s{(?<=\s)\S*/(gh|git|rm|wrangler|npx|bash|sh|zsh)(?=\s)}{$1}g;   # /usr/bin/gh -> gh
  my @w = grep { length } split / /, $s;
  next unless @w;
  # grep/rg only read: their patterns are text (unless a command substitution runs inside).
  my $first = 0; $first++ while $first < @w && $w[$first] =~ /^[A-Za-z_]\w*=/;
  next if !$hasSub && $first < @w && $w[$first] =~ /^(?:grep|egrep|fgrep|rg|ag|ack)$/;

  # gh repo
  block('repo-destroy', "gh repo $1") if $s =~ /\sgh\s+repo\s+(delete|archive)\s/;
  block('repo-visibility', 'gh repo edit --visibility') if $s =~ /\sgh\s+repo\s+edit\s/ && $s =~ /--visibility/;
  block('verb-in-variable', 'gh repo with the verb in a variable') if $s =~ /\sgh\s+repo\s+\$/;

  # gh api
  if ($s =~ /\sgh\s+api\s/) {
    my $method = '';
    $method = uc $1 if $s =~ /\s(?:-X|--method)(?:\s+|=)?([A-Za-z\$][\w\$\{\}]*)/;
    block('verb-in-variable', 'gh api with the method in a variable') if $method =~ /^\$/;
    block('gh-api-delete', 'gh api with method DELETE') if $method eq 'DELETE';
    if ($s =~ m{/(?:protection|rulesets|collaborators)(?:[/?\s]|$)}) {
      my $write = ($method =~ /^(?:POST|PUT|PATCH)$/) || ($method eq '' && $s =~ /\s(?:-f|-F|--field|--raw-field|--input)(?:\s|=)/);
      if ($write) {
        if ($is_review) { logh('gh-api-protection', 'allow-review') }
        else {
          logh('gh-api-protection', 'bypass-denied') if $raw =~ /BOT_GUARD_BYPASS=/;
          block('gh-api-protection', 'gh api writing protection/rulesets/collaborators (the review bot only, from its own directory)');
        }
      }
    }
  }

  # gh pr merge --admin
  block('pr-merge-admin', 'gh pr merge --admin') if $s =~ /\sgh\s+pr\s+merge\s/ && $s =~ /\s--admin(?:\s|=)/;

  # git push (global options -c, -C, --git-dir, --work-tree are parsed)
  if ($s =~ /\sgit((?:\s+(?:-c\s+\S+|-C\s+\S+|--git-dir(?:=\S+|\s+\S+)|--work-tree(?:=\S+|\s+\S+)|--namespace(?:=\S+|\s+\S+)|-[\w-]+(?:=\S+)?))*)\s+push(\s.*)$/) {
    my ($glob, $args) = ($1, $2);
    my ($dir, $gitdir);
    $dir = $1 if $glob =~ /-C\s+(\S+)/;
    $gitdir = $1 if $glob =~ /--git-dir(?:=|\s+)(\S+)/;
    my @a = grep { length } split / /, $args;
    my ($force, $del, $mirror, $nover) = (0, 0, 0, 0);
    my @pos;
    for (my $k = 0; $k < @a; $k++) {
      my $x = $a[$k];
      if ($x eq '--force' || $x =~ /^--force=/) { $force = 1 }
      elsif ($x =~ /^--force-with-lease|^--force-if-includes/) { $force = 1 }  # still rewrites main: blocked like --force
      elsif ($x eq '--delete') { $del = 1 }
      elsif ($x eq '--mirror') { $mirror = 1 }
      elsif ($x eq '--no-verify') { $nover = 1 }
      elsif ($x =~ /^(?:-o|--push-option|--repo|--receive-pack|--exec)$/) { $k++ }
      elsif ($x =~ /^--/) { }
      elsif ($x =~ /^-([A-Za-z]+)$/) { my $c = $1; $force = 1 if $c =~ /f/; $del = 1 if $c =~ /d/ }
      else { push @pos, $x }
    }
    block('push-no-verify', 'git push --no-verify') if $nover;
    block('push-mirror', 'git push --mirror') if $mirror;
    my @refs = @pos > 1 ? @pos[1 .. $#pos] : ();
    my $resolve = sub {
      my @g = ('git');
      if ($gitdir) { push @g, "--git-dir=" . ($gitdir =~ m{^/} ? $gitdir : "$cwd/$gitdir") }
      else { my $d = defined $dir ? ($dir =~ m{^/} ? $dir : ($dir =~ m{^~(.*)} ? "$home$1" : "$cwd/$dir")) : $cwd; push @g, '-C', $d }
      open(my $ph, '-|', @g, 'symbolic-ref', '--short', 'HEAD') or return '';
      my $b = <$ph> // ''; close $ph; chomp $b; return $b;
    };
    my $is_main = sub { my ($r) = @_; return $r =~ m{^\+?(?:[^:]*:)?(?:refs/heads/)?(?:main|master)$} };
    my $main_hit = 0;
    for my $r (@refs) {
      block('push-delete-main', 'git push deleting main/master') if $r =~ m{^:(?:refs/heads/)?(?:main|master)$} || ($del && $r =~ m{^(?:refs/heads/)?(?:main|master)$});
      $force = 1 if $r =~ /^\+/;
      if ($is_main->($r)) { $main_hit = 1 }
      elsif ($r =~ /^\+?(?:HEAD|@)(?::|$)/ && $r !~ /:./) { my $b = $resolve->(); $main_hit = 1 if $b eq '' || $b =~ /^(?:main|master)$/ }
    }
    if ($force) {
      block('force-push-main', 'git push --force to main/master') if $main_hit;
      if (!@refs) {
        my $b = $resolve->();
        block('force-push-main', "git push --force without a branch, and the current branch is '" . ($b || 'unknown') . "'") if $b eq '' || $b =~ /^(?:main|master)$/;
      }
    }
  }

  # wrangler: any delete (Worker, D1, R2, KV, Pages, queues, secrets), or a verb in a variable
  if ($s =~ /\swrangler\s/) {
    block('wrangler-delete', 'wrangler ... delete') if $s =~ /\swrangler\s(?:.*\s)?delete\s/;
    block('verb-in-variable', 'wrangler with the verb in a variable') if $s =~ /\swrangler\s+\$/;
  }

  # rm -rf on /, ~ or $HOME, or a glob directly under them (tokens are not glob-expanded here)
  if ($s =~ /\srm\s/) {
    my ($r, $f) = (0, 0);
    for my $x (@w) {
      if ($x eq '--recursive') { $r = 1 } elsif ($x eq '--force') { $f = 1 }
      elsif ($x eq '--no-preserve-root') { block('rm-rf-root', 'rm --no-preserve-root') }
      elsif ($x =~ /^-[A-Za-z]+$/) { $r = 1 if $x =~ /[rR]/; $f = 1 if $x =~ /f/ }
    }
    if ($r && $f) {
      for my $x (@w) {
        my $t = $x;
        # Any expansion of HOME is home: $HOME, ${HOME}, ${HOME:?}, ${HOME:-x}, ${HOME%/}, ~
        $t =~ s/^\$\{HOME(?:[^A-Za-z0-9_}][^}]*)?\}|^\$HOME(?![A-Za-z0-9_])|^~(?=\/|$)/\$HOME/;
        $t =~ s/^\Q$home\E(?=\/|$)/\$HOME/ if $home;
        $t =~ s{/+}{/}g;
        1 while $t =~ s{/(?:\.|\*|\.\*)$}{} || ($t ne '/' && $t =~ s{/$}{});
        $t = '/' if $t eq '';
        block('rm-rf-root', 'rm -rf on ~, / or $HOME') if $t eq '/' || $t eq '$HOME' || $t eq '/*';
        # A glob in the first path component under / or home: /u*, /[a-z]*, ~/.c*, $HOME/D*
        block('rm-rf-root', 'rm -rf on a glob directly under / or $HOME') if $t =~ m{^(?:/|\$HOME/)[^/]*[*?\[]};
      }
    }
  }
}
exit 0;
