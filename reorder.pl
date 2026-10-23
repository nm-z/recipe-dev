undef $/; my $s = <STDIN>;
$s =~ s{(/// The caller's module supplies the header.*?\n/// The text is cached under the native artifact directory[^\n]*\n)(/// The forward declaration of function.*?\n\}\n)}{$2$1}s or die 'no match';
print $s;
