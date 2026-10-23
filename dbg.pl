#!/usr/bin/perl
# ptxmatch REFERENCE.ptx CANDIDATE.ptx [function...]
# Compares two PTX files function by function, ignoring register names and arithmetic:
# each function's parameter signature, and its ordered list of memory, atomic, fence,
# barrier, special-register and call operations with state space, type and immediate
# offset. Prints every difference; exits 0 only when the named (or all reference)
# functions match.
use strict; use warnings;
my ($ref, $cand, @only) = @ARGV;
# Bit, unsigned and signed integers of one width move the same bits, so .b32, .u32
# and .s32 compare equal; cache hints do not change results and are dropped.
sub normal { my ($op) = @_; $op =~ s/\.(?:ca|cg|cs|lu|cv|nc|wb|wt)(?=\.|$)//g; $op =~ s/\.[bus](8|16|32|64)\b/.i$1/g; return $op; }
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
		my @ops;
		for my $stmt (split /;/, $body) {
			$stmt =~ s/^\s*(?:\$?[\w\$]+:\s*)+//; $stmt =~ s/^\s*\@!?%?\w+\s+//; $stmt =~ s/^\s+|\s+$//g;
			next unless $stmt =~ /^([a-z][\w.]*)\s*(.*)$/s; my ($op, $args) = ($1, $2);
			if ($op =~ /^(ld|st|atom|red|cvta)\b/ && $op !~ /^ld\.param|^st\.param/) {
				my $off = $args =~ /\[[^\]+]*?(?:\+\s*(-?\d+))?\]/ ? ($1 // 0) : '';
				push @ops, normal($op) . " +$off";
			} elsif ($op =~ /^(membar|fence|bar|barrier)\b/) { push @ops, $op; }
			elsif ($op eq 'call' || $op =~ /^call\./) { my ($target) = $args =~ /,?\s*([A-Za-z_\$][\w\$]*)\s*,\s*\(/; ($target) = $args =~ /^\s*(?:\([^)]*\)\s*,\s*)?([A-Za-z_\$][\w\$]*)/ unless $target; push @ops, "call " . ($target // '?'); }
			elsif ($op =~ /^mov/ && $args =~ /(%(?:globaltimer|clock64|clock|tid|ntid|ctaid|nctaid|laneid|warpid|smid)\.?\w*)/) { push @ops, "special $1"; }
			elsif ($op =~ /^(shfl|vote|activemask)\b/) { push @ops, $op; }
		}
		$fn{$name} = { sig => join(',', @sig), ops => \@ops };
	}
	return \%fn;
}
my ($r, $c) = (parse($ref), parse($cand)); print "CAND: #!/usr/bin/perl
# ptxmatch REFERENCE.ptx CANDIDATE.ptx [function...]
# Compares two PTX files function by function, ignoring register names and arithmetic:
# each function's parameter signature, and its ordered list of memory, atomic, fence,
# barrier, special-register and call operations with state space, type and immediate
# offset. Prints every difference; exits 0 only when the named (or all reference)
# functions match.
use strict; use warnings;
my ($ref, $cand, @only) = @ARGV;
# Bit, unsigned and signed integers of one width move the same bits, so .b32, .u32
# and .s32 compare equal; cache hints do not change results and are dropped.
sub normal { my ($op) = @_; $op =~ s/\.(?:ca|cg|cs|lu|cv|nc|wb|wt)(?=\.|$)//g; $op =~ s/\.[bus](8|16|32|64)\b/.i$1/g; return $op; }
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
		my @ops;
		for my $stmt (split /;/, $body) {
			$stmt =~ s/^\s*(?:\$?[\w\$]+:\s*)+//; $stmt =~ s/^\s*\@!?%?\w+\s+//; $stmt =~ s/^\s+|\s+$//g;
			next unless $stmt =~ /^([a-z][\w.]*)\s*(.*)$/s; my ($op, $args) = ($1, $2);
			if ($op =~ /^(ld|st|atom|red|cvta)\b/ && $op !~ /^ld\.param|^st\.param/) {
				my $off = $args =~ /\[[^\]+]*?(?:\+\s*(-?\d+))?\]/ ? ($1 // 0) : '';
				push @ops, normal($op) . " +$off";
			} elsif ($op =~ /^(membar|fence|bar|barrier)\b/) { push @ops, $op; }
			elsif ($op eq 'call' || $op =~ /^call\./) { my ($target) = $args =~ /,?\s*([A-Za-z_\$][\w\$]*)\s*,\s*\(/; ($target) = $args =~ /^\s*(?:\([^)]*\)\s*,\s*)?([A-Za-z_\$][\w\$]*)/ unless $target; push @ops, "call " . ($target // '?'); }
			elsif ($op =~ /^mov/ && $args =~ /(%(?:globaltimer|clock64|clock|tid|ntid|ctaid|nctaid|laneid|warpid|smid)\.?\w*)/) { push @ops, "special $1"; }
			elsif ($op =~ /^(shfl|vote|activemask)\b/) { push @ops, $op; }
		}
		$fn{$name} = { sig => join(',', @sig), ops => \@ops };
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
	if (@diff) { $bad++; print "$name: operation counts differ (reference minus candidate):\n"; printf "\t%+d %s\n", $count{$_}, $_ for @diff; }
	else { my $ordered = join("\n", @{$a->{ops}}) eq join("\n", @{$b->{ops}}); print "$name: match", ($ordered ? "" : " (same operations, different order)"), " (", scalar(@{$a->{ops}}), " operations)\n"; }
}
exit($bad ? 1 : 0);

" for @{$c->{split_combine}{ops}}; print "REF: #!/usr/bin/perl
# ptxmatch REFERENCE.ptx CANDIDATE.ptx [function...]
# Compares two PTX files function by function, ignoring register names and arithmetic:
# each function's parameter signature, and its ordered list of memory, atomic, fence,
# barrier, special-register and call operations with state space, type and immediate
# offset. Prints every difference; exits 0 only when the named (or all reference)
# functions match.
use strict; use warnings;
my ($ref, $cand, @only) = @ARGV;
# Bit, unsigned and signed integers of one width move the same bits, so .b32, .u32
# and .s32 compare equal; cache hints do not change results and are dropped.
sub normal { my ($op) = @_; $op =~ s/\.(?:ca|cg|cs|lu|cv|nc|wb|wt)(?=\.|$)//g; $op =~ s/\.[bus](8|16|32|64)\b/.i$1/g; return $op; }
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
		my @ops;
		for my $stmt (split /;/, $body) {
			$stmt =~ s/^\s*(?:\$?[\w\$]+:\s*)+//; $stmt =~ s/^\s*\@!?%?\w+\s+//; $stmt =~ s/^\s+|\s+$//g;
			next unless $stmt =~ /^([a-z][\w.]*)\s*(.*)$/s; my ($op, $args) = ($1, $2);
			if ($op =~ /^(ld|st|atom|red|cvta)\b/ && $op !~ /^ld\.param|^st\.param/) {
				my $off = $args =~ /\[[^\]+]*?(?:\+\s*(-?\d+))?\]/ ? ($1 // 0) : '';
				push @ops, normal($op) . " +$off";
			} elsif ($op =~ /^(membar|fence|bar|barrier)\b/) { push @ops, $op; }
			elsif ($op eq 'call' || $op =~ /^call\./) { my ($target) = $args =~ /,?\s*([A-Za-z_\$][\w\$]*)\s*,\s*\(/; ($target) = $args =~ /^\s*(?:\([^)]*\)\s*,\s*)?([A-Za-z_\$][\w\$]*)/ unless $target; push @ops, "call " . ($target // '?'); }
			elsif ($op =~ /^mov/ && $args =~ /(%(?:globaltimer|clock64|clock|tid|ntid|ctaid|nctaid|laneid|warpid|smid)\.?\w*)/) { push @ops, "special $1"; }
			elsif ($op =~ /^(shfl|vote|activemask)\b/) { push @ops, $op; }
		}
		$fn{$name} = { sig => join(',', @sig), ops => \@ops };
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
	if (@diff) { $bad++; print "$name: operation counts differ (reference minus candidate):\n"; printf "\t%+d %s\n", $count{$_}, $_ for @diff; }
	else { my $ordered = join("\n", @{$a->{ops}}) eq join("\n", @{$b->{ops}}); print "$name: match", ($ordered ? "" : " (same operations, different order)"), " (", scalar(@{$a->{ops}}), " operations)\n"; }
}
exit($bad ? 1 : 0);

" for @{$r->{split_combine}{ops}};
my @names = @only ? @only : sort keys %$r;
my $bad = 0;
for my $name (@names) {
	my $a = $r->{$name} or do { print "$name: not in reference\n"; $bad++; next };
	my $b = $c->{$name} or do { print "$name: missing from candidate\n"; $bad++; next };
	if ($a->{sig} ne $b->{sig}) { print "$name: signature $a->{sig} vs $b->{sig}\n"; $bad++; }
	my %count; $count{$_}++ for @{$a->{ops}}; $count{$_}-- for @{$b->{ops}};
	my @diff = grep { $count{$_} } sort keys %count;
	if (@diff) { $bad++; print "$name: operation counts differ (reference minus candidate):\n"; printf "\t%+d %s\n", $count{$_}, $_ for @diff; }
	else { my $ordered = join("\n", @{$a->{ops}}) eq join("\n", @{$b->{ops}}); print "$name: match", ($ordered ? "" : " (same operations, different order)"), " (", scalar(@{$a->{ops}}), " operations)\n"; }
}
exit($bad ? 1 : 0);
