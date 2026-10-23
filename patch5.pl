undef $/;
my $s = <STDIN>;
my $new = <<'EOF';
fn chunk_of(text: &str, name: &str) -> Option<(usize, usize)> {
	let mut headers: Vec<(String, usize)> = Vec::new();
	let mut at = 0;
	for line in text.split_inclusive('\n') {
		if line.starts_with(".visible") || line.starts_with(".func") || line.starts_with(".entry") {
			let body = line.trim_start_matches(".visible").trim_start();
			let body = body.trim_start_matches(".func").trim_start_matches(".entry").trim_start();
			let body = if body.starts_with('(') { &body[body.find(')').unwrap_or(0) + 1..] } else { body };
			let identifier: String = body.trim_start().chars().take_while(|character| character.is_alphanumeric() || *character == '_').collect();
			headers.push((identifier, at));
		}
		at += line.len();
	}
	let index = headers.iter().position(|(identifier, _)| identifier == name)?;
	Some((headers[index].1, headers.get(index + 1).map_or(text.len(), |next| next.1)))
}
EOF
$s =~ s/fn chunk_of\(text: &str, name: &str\) -> Option<\(usize, usize\)> \{.*?\n\}\n/$new/s or die "1";
$s =~ s/else \{ native_nvidia_functions\("expert-forward", &expert_forward::expert_forward_ir\(\)\) \} \}/else { Ok(mix_hand(native_nvidia_functions("expert-forward", &expert_forward::expert_forward_ir())?, expert_forward_functions().to_owned())) } }/ or die "2";
print $s;
