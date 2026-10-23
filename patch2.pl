undef $/;
my $s = <STDIN>;
my $new = <<'EOF';
fn hand(name: &str) -> bool { std::env::var("RECIPE_HAND").map_or(false, |value| value.split(',').any(|part| part == name)) }
fn hand_p2p_text() -> String { let source = include_str!("barrier.ptx"); let start = source.find("// Hand-owned sm_52 peer publication.").unwrap(); let end = source[start..].find("// Persistent all-SM packed layer chain.").unwrap() + start; source[start..end].to_owned() }
fn hand_local_text() -> String { hand_p2p_text().lines().filter(|line| !line.trim_start().starts_with("//")).collect::<Vec<_>>().join("\n").replace("p2p_wait", "split_local_wait").replace("p2p_publish", "split_local_publish").replace("membar.sys", "membar.gl") }
fn hand_transport_text() -> String { let source = include_str!("barrier.ptx"); source[source.find("// Expert split transport.").unwrap()..].to_owned() }
fn chunk_of(text: &str, name: &str) -> Option<(usize, usize)> {
	let at = text.find(&format!(" {name}("))?;
	let start = text[..at].rfind("\n.visible .func").map(|index| index + 1)?;
	let end = text[at..].find("\n.visible .func").map_or(text.len(), |index| at + index + 1);
	Some((start, end))
}
fn mix_hand(derived: String, hand_text: String) -> String {
	let Ok(list) = std::env::var("RECIPE_HAND_FUNCS") else { return derived };
	let mut text = derived;
	for name in list.split(',').filter(|name| !name.is_empty()) {
		if let (Some((start, end)), Some((hand_start, hand_end))) = (chunk_of(&text, name), chunk_of(&hand_text, name)) {
			text.replace_range(start..end, &hand_text[hand_start..hand_end]);
			eprintln!("hand function {name}");
		}
	}
	text
}
pub fn p2p_functions() -> Result<String> {
	if hand("p2p") { return Ok(hand_p2p_text()); }
	Ok(mix_hand(native_nvidia_functions("p2p", &p2p_ir(P2pScope::Peer))?, hand_p2p_text()))
}
EOF
my $new2 = <<'EOF';
fn local_p2p_functions() -> Result<String> {
	if hand("p2p") { return Ok(hand_local_text()); }
	Ok(mix_hand(native_nvidia_functions("p2p", &p2p_ir(P2pScope::Local))?, hand_local_text()))
}
EOF
my $new3 = <<'EOF';
pub fn expert_split_functions() -> Result<String> {
	if hand("transport") { return Ok(hand_transport_text()); }
	Ok(mix_hand(native_nvidia_functions("expert-split", &expert_split_ir())?, hand_transport_text()))
}
EOF
$s =~ s/fn hand\(name: &str\).*?\n\}\n(?=\/\/\/ The die-local copy)/$new/s or die "1";
$s =~ s/fn local_p2p_functions\(\) -> Result<String> \{.*?\n\}\n/$new2/s or die "2";
$s =~ s/pub fn expert_split_functions\(\) -> Result<String> \{.*?\n\}\n/$new3/s or die "3";
print $s;
