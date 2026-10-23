my ($path, $name) = @ARGV;
open(my $f, "<", $path) or die; local $/; my $t = <$f>;
$t =~ s{//[^\n]*}{}g; $t =~ s{/\*.*?\*/}{}gs;
if ($t =~ /\.(?:func|entry)\s*(?:\(\s*\.param\s+[^)]*\)\s*)?\Q$name\E\s*\(([^)]*)\)\s*(?:\.\w+[^{]*)?\{/g) {
  my $start = pos($t); my $depth = 1; my $at = $start;
  while ($depth > 0 && $at < length $t) { my $c = substr($t, $at++, 1); $depth++ if $c eq "{"; $depth-- if $c eq "}"; }
  my $body = substr($t, $start, $at - $start - 1);
  for my $stmt (split /;/, $body) {
    $stmt =~ s/^\s*(?:\$?[\w\$]+:\s*)+//; $stmt =~ s/^\s*\@!?%?\w+\s+//; $stmt =~ s/^\s+|\s+$//g;
    next unless $stmt =~ /^([a-z][\w.]*)\s*(.*)$/s; my ($op, $args) = ($1, $2);
    if ($op =~ /^(ld|st|atom|red|cvta)\b/ && $op !~ /^ld\.param|^st\.param/) { my $off = $args =~ /\[[^\]+]*?(?:\+\s*(-?\d+))?\]/ ? ($1 // 0) : ""; print "$op +$off\n"; }
    elsif ($op =~ /^(membar|fence|bar|barrier)\b/) { print "$op\n"; }
    elsif ($op eq "call" || $op =~ /^call\./) { my ($t2) = $args =~ /^\s*(?:\([^)]*\)\s*,\s*)?([A-Za-z_\$][\w\$]*)/; my ($t3) = $args =~ /,?\s*([A-Za-z_\$][\w\$]*)\s*,\s*\(/; print "call ", ($t3 // $t2 // "?"), "\n"; }
    elsif ($op =~ /^mov/ && $args =~ /(%(?:globaltimer|clock64|clock|tid|ntid|ctaid|nctaid|laneid|warpid|smid)\.?\w*)/) { print "special $1\n"; }
  }
}
