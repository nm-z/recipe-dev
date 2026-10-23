undef $/;
my $s = <STDIN>;
$s =~ s/Some\(expert_forward_functions\(\)\.to_owned\(\)\)/Some(forward_functions()?)/ or die "1";
$s =~ s/PackedMatvec::ptx\(\), expert_forward_functions\(\)\.to_owned\(\)\)\)/PackedMatvec::ptx(), forward_functions()?))/ or die "2";
$s =~ s/(\tif ir\.contains\("split_main_forward"\) \{parts\.push\(b"expert-device-link-O1-v1"\);\}\n)/\tlet forward_text = if ir.contains("split_main_forward") { forward_functions()? } else { String::new() };\n\tparts.push(forward_text.as_bytes());\n$1/ or die "3";
$s =~ s/(fn hand\(name: &str\) -> bool)/fn forward_functions() -> Result<String> { if hand("xfwd") { Ok(expert_forward_functions().to_owned()) } else { native_nvidia_functions("expert-forward", &expert_forward::expert_forward_ir()) } }\n$1/ or die "4";
print $s;
