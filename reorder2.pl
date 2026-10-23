undef $/; my $s = <STDIN>;
$s =~ s{(/// Compile LLVM IR with the NVIDIA clang and llc stages[^\n]*\n)(/// The forward declaration of function.*?\n\}\n)}{$2$1}s or die 'no match';
print $s;
