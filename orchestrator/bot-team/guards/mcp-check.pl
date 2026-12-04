#!/usr/bin/perl
# mcp-check.pl: reads a Cloudflare MCP tool input (the execute code, or the whole input as text) on
# stdin. Prints at most one "BLOCK<TAB>rule<TAB>reason" line.
# DELETE is blocked by default; only paths on the allowlist may be deleted. A method that is not a plain GET, POST,
# PUT, PATCH or HEAD string ("DEL"+"ETE", a variable) counts as a possible DELETE.
# Base64 in the code (atob("..."), Buffer.from("...", "base64")) is decoded and checked too; a decode of anything but
# a string literal, in code that queries D1, is blocked (its SQL can't be seen).
# Config (environment, from guard.conf): BOT_GUARD_MCP_DELETE_ALLOW, regexes separated by spaces (default: a build's
# environment variables).
use strict; use warnings;
use MIME::Base64 qw(decode_base64);
local $/; my $t = <STDIN>; $t = '' unless defined $t;
sub block { print "BLOCK\t$_[0]\t$_[1]\n"; exit 0 }

# Paths whose DELETE is reversible or regenerable.
my @allow = map { qr{$_} } grep { length } split /\s+/,
  ($ENV{BOT_GUARD_MCP_DELETE_ALLOW} // '/builds/triggers/[^/]+/environment_variables/[^/]+$');

# Base64-encoded text: decode the literals and check them with the rest; a computed decode near D1 is unknowable.
{
  my $decoded = '';
  while ($t =~ /\batob\s*\(\s*(["'`])([A-Za-z0-9+\/=\s]*)\1\s*\)|\bBuffer\.from\s*\(\s*(["'`])([A-Za-z0-9+\/=\s]*)\3\s*,\s*["'`]base64["'`]\s*\)/g) {
    $decoded .= "\n" . decode_base64(defined $2 ? $2 : $4);
  }
  my $computed = ($t =~ /\batob\s*\(\s*(?!["'`][A-Za-z0-9+\/=\s]*["'`]\s*\))/ || $t =~ /\bBuffer\.from\s*\(\s*(?!["'`][A-Za-z0-9+\/=\s]*["'`]\s*,)[^)]*base64/);
  block('cf-sql-encoded', 'base64 decoded at run time in code that queries D1 (the SQL cannot be checked)')
    if $computed && $t =~ m{d1/database}i;
  $t .= $decoded;
}

my $odd_method = ($t =~ /\bmethod\s*:\s*(?!(["'`])(?:GET|POST|PUT|PATCH|HEAD)\1\s*[,}\n])/i);
if ($t =~ /["'`]DELETE["'`]/i || $odd_method) {
  my @paths;
  while ($t =~ /\bpath\s*:\s*(["'`])((?:(?!\1).)*)\1/g) { push @paths, $2 }
  my @bad = grep { my $p = $_; !grep { $p =~ $_ } @allow } @paths;
  block('cf-delete', 'method DELETE (or a method that is not a plain string) outside the allowlist') if !@paths || @bad;
}

# SQL: comments stripped first, so DROP/**/TABLE is caught.
my $s = lc $t;
$s =~ s{/\*.*?\*/}{ }gs;
$s =~ s{(?:^|(?<=\s))--(?=\s)[^\n]*}{ }g;
$s =~ s/\\n/ /g;
$s =~ s/\s+/ /g;
block('cf-sql-drop', 'SQL DROP') if $s =~ /\bdrop\s+(?:table|index|view|trigger|database|schema|column)\b/;
block('cf-sql-truncate', 'SQL TRUNCATE') if $s =~ /\btruncate\s+(?:table\s+)?[\w"`\[]/;
# always_true(where clause): 1, true, not 0, x = x, 1 <> 2, 2 > 1 ..., in the whole clause or in one OR branch.
sub always_true {
  my ($w) = @_;
  for my $b (split /\bor\b/, $w) {
    (my $x = $b) =~ s/[()]/ /g; $x =~ s/^\s+|\s+$//g;
    return 1 if $x =~ /^(?:1|true|not\s+(?:0|false))$/;
    return 1 if $x =~ /^(\S+)\s*(?:=|==|is)\s*(\S+)$/ && $1 eq $2;
    if ($x =~ /^(-?\d+)\s*(<>|!=|>=|<=|>|<)\s*(-?\d+)$/) {
      my ($a, $op, $c) = ($1, $2, $3);
      return 1 if ($op =~ /^(?:<>|!=)$/ && $a != $c) || ($op eq '>' && $a > $c) || ($op eq '<' && $a < $c)
        || ($op eq '>=' && $a >= $c) || ($op eq '<=' && $a <= $c);
    }
  }
  return 0;
}
while ($s =~ /\bdelete\s+from\s+([^;"'`]*)/g) {
  my $st = $1;
  block('cf-sql-delete', 'SQL DELETE FROM without WHERE') if $st !~ /\bwhere\b(.*)$/s;
  block('cf-sql-delete', 'SQL DELETE FROM with an always-true WHERE') if always_true($1);
}
exit 0;
