my $path = shift; open(my $f, "<", $path) or die; local $/; my $t = <$f>;
$t =~ s{//[^\n]*}{}g; $t =~ s{/\*.*?\*/}{}gs;
my ($name) = @ARGV;
if ($t =~ /\.visible\s+\.func\s*(?:\([^)]*\)\s*)?\Q$name\E\s*\(/g) {
  my $start = pos($t); my $depth = 1; my $at = $start;
  while ($depth > 0 && $at < length $t) { my $c = substr($t, $at++, 1); $depth++ if $c eq "{"; $depth-- if $c eq "}"; }
  my $body = substr($t, $start, $at - $start - 1);
  for my $stmt (split /;/, $body) { $stmt =~ s/^\s+|\s+$//g; print "[$stmt]\n" if $stmt =~ /(ld|st)\./ && $stmt !~ /param/; }
}
