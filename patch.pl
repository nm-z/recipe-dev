undef $/;
my $s = <STDIN>;
my $r1 = <<'EOF';
fn hand(name: &str) -> bool { std::env::var("RECIPE_HAND").map_or(false, |value| value.split(',').any(|part| part == name)) }
pub fn p2p_functions() -> Result<String> {
	if hand("p2p") { let source = include_str!("barrier.ptx"); let start = source.find("// Hand-owned sm_52 peer publication.").unwrap(); let end = source[start..].find("// Persistent all-SM packed layer chain.").unwrap() + start; return Ok(source[start..end].to_owned()); }
	native_nvidia_functions("p2p", &p2p_ir(P2pScope::Peer))
}
EOF
my $r2 = <<'EOF';
fn local_p2p_functions() -> Result<String> {
	if hand("p2p") { return Ok(p2p_functions()?.lines().filter(|line| !line.trim_start().starts_with("//")).collect::<Vec<_>>().join("\n").replace("p2p_wait", "split_local_wait").replace("p2p_publish", "split_local_publish").replace("membar.sys", "membar.gl")); }
	native_nvidia_functions("p2p", &p2p_ir(P2pScope::Local))
}
EOF
my $r3 = <<'EOF';
pub fn expert_split_functions() -> Result<String> {
	if hand("transport") { let source = include_str!("barrier.ptx"); return Ok(source[source.find("// Expert split transport.").unwrap()..].to_owned()); }
	native_nvidia_functions("expert-split", &expert_split_ir())
}
EOF
my $r4 = 'pub fn ptx() -> Result<String> { if !hand("mtp") { return native_nvidia_functions("mtp", &Self::ir()); } let source = include_str!("mtp.ptx");';
$s =~ s/pub fn p2p_functions\(\) -> Result<String> \{ native_nvidia_functions\("p2p", &p2p_ir\(P2pScope::Peer\)\) \}\n/$r1/ or die "1";
$s =~ s/fn local_p2p_functions\(\) -> Result<String> \{ native_nvidia_functions\("p2p", &p2p_ir\(P2pScope::Local\)\) \}\n/$r2/ or die "2";
$s =~ s/pub fn expert_split_functions\(\) -> Result<String> \{ native_nvidia_functions\("expert-split", &expert_split_ir\(\)\) \}\n/$r3/ or die "3";
$s =~ s/pub fn ptx\(\) -> Result<String> \{ let source = include_str!\("mtp.ptx"\);/$r4/ or die "4";
print $s;
