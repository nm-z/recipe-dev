#!/usr/bin/perl
# ptxmatch REFERENCE.ptx CANDIDATE.ptx [function...]
# Compares two PTX files function by function, ignoring register names and arithmetic:
# each function's parameter signature, and its memory, atomic, fence, barrier,
# special-register and call operations by kind and count. Accesses another CTA or die
# can observe (volatile, atomic, .cg/.cv/.nc), fences, barriers and calls must also
# keep their order. Immediate offsets depend on how LLVM folds base addresses, so
# offset differences are reported, not failed. Exits 0 when every function matches.
use strict; use warnings;
my ($ref, $cand, @only) = @ARGV;
# A memory operation moves bits, so .b32, .u32, .s32 and .f32 of one width compare
# equal. Hints that only steer caching for speed (.ca .cs .lu .wb .wt) are dropped;
# .cg, .cv, .nc and .volatile decide what another CTA or die can see, so they stay.
sub normal { my ($op) = @_; $op =~ s/\.(?:ca|cs|lu|wb|wt)(?=\.|$)//g; $op =~ s/\.[bfus](8|16|32|64)\b/.x$1/g; return $op; }
die "usage: ptxmatch REFERENCE.ptx CANDIDATE.ptx [function...]\n" unless $cand;
sub parse {
	my ($path) = @_; open(my $f, '<', $path) or die "$path: $!\n"; local $/; my $t = <$f>;
	$t =~ s{//[^\n]*}{}g; $t =~ s{/\*.*?\*/}{}gs;
	my %fn;
	while ($t =~ /\.(?:func|entry)\s*(?:\(\s*\.param\s+[^)]*\)\s*)?([A-Za-z_\$][\w\$]*)\s*\(([^)]*)\)\s*(?:\.\w+[^{]*)?\{/g) {
		my ($name, $params, $start) = ($1, $2, pos($t));
		my ($depth, $at) = (1, $start);
		while ($depth > 0 && $at < length $t) { my $c = substr($t, $at++, 1); $depth++ if $c eq '{'; $depth-- if $c eq '}'; }
		my $body = substr($t, $start, $at - $start - 1);
		my @sig = map { /\.param\s+\.(\w+)/ ? normal(".$1") : () } split /,/, $params;
		my (@ops, @plain);
		for my $stmt (split /;/, $body) {
			$stmt =~ s/^\s*(?:\$?[\w\$]+:\s*)+//; $stmt =~ s/^\s*\@!?%?\w+\s+//; $stmt =~ s/^\s+|\s+$//g;
			next unless $stmt =~ /^([a-z][\w.]*)\s*(.*)$/s; my ($op, $args) = ($1, $2);
			if ($op =~ /^(ld|st|atom|red)\b/ && $op !~ /^ld\.param|^st\.param/) {
				my $off = $args =~ /\[[^\]+]*?(?:\+\s*(-?\d+))?\]/ ? ($1 // 0) : 0;
				# A vector access moves the same bytes as its scalar parts, so .v2/.v4
				# expands into one entry per element at its own offset.
				my $scalar = normal($op); my ($lanes, $bits) = (1, 0);
				if ($scalar =~ s/\.v([24])(?=\.)//) { $lanes = $1; ($bits) = $scalar =~ /\.x(8|16|32|64)\b/; }
				# An immediate offset depends on how LLVM folds constants into the base
				# register, so offsets are kept for the report only.
				for my $lane (0 .. $lanes - 1) {
					my $at = $off + ($bits ? $lane * $bits / 8 : 0);
					push @ops, $scalar; push @plain, "$scalar +$at";
				}
			} elsif ($op =~ /^(membar|fence|bar|barrier)\b/) { push @ops, $op; }
			elsif ($op eq 'call' || $op =~ /^call\./) { my ($target) = $args =~ /,?\s*([A-Za-z_\$][\w\$]*)\s*,\s*\(/; ($target) = $args =~ /^\s*(?:\([^)]*\)\s*,\s*)?([A-Za-z_\$][\w\$]*)/ unless $target; push @ops, "call " . ($target // '?'); }
			elsif ($op =~ /^mov/ && $args =~ /(%(?:globaltimer|clock64|clock|tid|ntid|ctaid|nctaid|laneid|warpid|smid)\.?\w*)/) { push @ops, "special $1"; }
			elsif ($op =~ /^(shfl|vote|activemask)\b/) { push @ops, $op; }
		}
		$fn{$name} = { sig => join(',', @sig), ops => \@ops, plain => \@plain };
	}
	return \%fn;
}
my ($r, $c) = (parse($ref), parse($cand));
my @names = @only ? @only : sort keys %$r;
my $bad = 0;
for my $name (@names) {
	my $a = $r->{$name} or do { print "$name: not in reference\n"; $bad++; next };
	my $b = $c->{$name} or do { print "$name: missing from candidate\n"; $bad++; next };
	if ($a->{sig} ne $b->{sig}) { print "$name: signature $a->{sig} vs $b->{sig}\n"; $bad++; }
	my %count; $count{$_}++ for @{$a->{ops}}; $count{$_}-- for @{$b->{ops}};
	my @diff = grep { $count{$_} } sort keys %count;
	my $observed = sub { join("\n", grep { /volatile|\.cg|\.cv|\.nc|^atom|^red|^membar|^fence|^bar|^call/ } @{$_[0]}) };
	if (@diff) { $bad++; print "$name: operation counts differ (reference minus candidate):\n"; printf "\t%+d %s\n", $count{$_}, $_ for @diff; }
	elsif ($observed->($a->{ops}) ne $observed->($b->{ops})) { $bad++; print "$name: volatile, atomic, cache-bypassing, fence, barrier or call order differs\n"; }
	else {
		my $ordered = join("\n", @{$a->{ops}}) eq join("\n", @{$b->{ops}});
		print "$name: match", ($ordered ? "" : " (same operations, different order)"), " (", scalar(@{$a->{ops}}), " operations)\n";
		my %offset; $offset{$_}++ for @{$a->{plain}}; $offset{$_}-- for @{$b->{plain}};
		my @moved = grep { $offset{$_} } sort keys %offset;
		if (@moved) { print "\tnote: access offsets differ (reference minus candidate):\n"; printf "\t\t%+d %s\n", $offset{$_}, $_ for @moved; }
	}
}
exit($bad ? 1 : 0);
