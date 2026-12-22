//! Cuts the first blocks of a model whose GGUF shards lie on a web server.
//! Usage: cut BLOCKS OUTPUT URL...
//! It fetches the headers and only the bytes of the tensors it keeps. The
//! per-layer token table stays a hole in the output, so its rows read as zero.
//! With CUT_HOLES set every tensor does but the decays of the delta blocks,
//! whose sign the graph is built from.
use std::collections::HashMap;
use std::io::{Seek, SeekFrom, Write};
use std::process::{Command, Stdio};

struct Tensor { name: String, shape: Vec<u64>, kind: u32, url: String, from: u64, bytes: u64 }
struct Reader { data: Vec<u8>, at: usize }
impl Reader {
	fn take(&mut self, count: usize) -> &[u8] { self.at += count; &self.data[self.at - count..self.at] }
	fn u32(&mut self) -> u32 { u32::from_le_bytes(self.take(4).try_into().unwrap()) }
	fn u64(&mut self) -> u64 { u64::from_le_bytes(self.take(8).try_into().unwrap()) }
	fn text(&mut self) -> String { let count = self.u64() as usize; String::from_utf8(self.take(count).to_vec()).expect("a name is not UTF-8") }
	fn skip(&mut self, kind: u32) {
		match kind {
			0 | 1 | 7 => self.at += 1,
			2 | 3 => self.at += 2,
			4..=6 => self.at += 4,
			10..=12 => self.at += 8,
			8 => { self.text(); }
			9 => { let (kind, count) = (self.u32(), self.u64()); for _ in 0..count { self.skip(kind); } }
			_ => panic!("metadata type {kind}"),
		}
	}
}
fn curl(url: &str, from: u64, bytes: u64) -> Command {
	let mut command = Command::new("curl");
	command.args(["-fsSL", "--retry", "5", "--retry-all-errors", "-r", &format!("{from}-{}", from + bytes - 1), url]);
	command
}
fn block_bytes(kind: u32) -> (u64, u64) {
	match kind {
		0 => (1, 4), 1 | 30 => (1, 2), 2 | 20 => (32, 18), 6 => (32, 22), 8 => (32, 34), 10 => (256, 84), 11 | 21 => (256, 110), 12 => (256, 144), 13 => (256, 176), 14 => (256, 210),
		16 => (256, 66), 17 => (256, 74), 18 => (256, 104), 22 => (256, 82), 23 => (256, 136), 42 => (64, 18),
		_ => panic!("tensor type {kind}"),
	}
}
fn text(out: &mut Vec<u8>, value: &str) { out.extend((value.len() as u64).to_le_bytes()); out.extend(value.as_bytes()); }

fn main() {
	let arguments = std::env::args().skip(1).collect::<Vec<_>>();
	let blocks = arguments[0].parse::<u32>().expect("BLOCKS is a number");
	let (mut metadata, mut pairs, mut tensors) = (Vec::new(), 0u64, Vec::new());
	for url in &arguments[2..] {
		let header = curl(url, 0, 16 << 20).output().expect("curl is missing");
		assert!(header.status.success(), "{url}: {}", String::from_utf8_lossy(&header.stderr));
		let mut reader = Reader { data: header.stdout, at: 0 };
		assert_eq!(reader.take(4), b"GGUF");
		reader.u32();
		let (count, entries) = (reader.u64(), reader.u64());
		for _ in 0..entries {
			let start = reader.at;
			let key = reader.text();
			let kind = reader.u32();
			let value = reader.at;
			reader.skip(kind);
			// The later shards repeat only the keys of the split itself.
			if key.starts_with("split.") { continue; }
			let mut raw = reader.data[start..reader.at].to_vec();
			if key.ends_with(".block_count") {
				println!("{key} {} -> {blocks}", u32::from_le_bytes(reader.data[value..value + 4].try_into().unwrap()));
				raw.splice(value - start.., blocks.to_le_bytes());
			}
			metadata.extend(raw);
			pairs += 1;
		}
		let first = tensors.len();
		for _ in 0..count {
			let name = reader.text();
			let shape = (0..reader.u32()).map(|_| reader.u64()).collect::<Vec<_>>();
			let kind = reader.u32();
			let (values, stride) = block_bytes(kind);
			let bytes = shape.iter().product::<u64>() / values * stride;
			tensors.push(Tensor { name, shape, kind, url: url.clone(), from: reader.u64(), bytes });
		}
		let data = (reader.at as u64).next_multiple_of(32);
		tensors[first..].iter_mut().for_each(|tensor| tensor.from += data);
	}
	tensors.retain(|tensor| tensor.name.strip_prefix("blk.").and_then(|rest| rest.split('.').next()?.parse::<u32>().ok()).is_none_or(|block| block < blocks));
	let mut out = b"GGUF".to_vec();
	out.extend(3u32.to_le_bytes());
	out.extend((tensors.len() as u64).to_le_bytes());
	out.extend(pairs.to_le_bytes());
	out.extend(metadata);
	let (mut at, mut kinds) = (0u64, HashMap::<u32, u64>::new());
	let mut offsets = Vec::new();
	for tensor in &tensors {
		text(&mut out, &tensor.name);
		out.extend((tensor.shape.len() as u32).to_le_bytes());
		tensor.shape.iter().for_each(|dimension| out.extend(dimension.to_le_bytes()));
		out.extend(tensor.kind.to_le_bytes());
		out.extend(at.to_le_bytes());
		offsets.push(at);
		at = (at + tensor.bytes).next_multiple_of(32);
		*kinds.entry(tensor.kind).or_default() += 1;
	}
	out.resize(out.len().next_multiple_of(32), 0);
	let data = out.len() as u64;
	let mut file = std::fs::File::create(&arguments[1]).expect("cannot create the output");
	file.write_all(&out).expect("cannot write the header");
	file.set_len(data + at).expect("cannot size the output");
	let (mut fetched, holes) = (0, std::env::var_os("CUT_HOLES").is_some());
	for (tensor, offset) in tensors.iter().zip(offsets) {
		if holes && !tensor.name.ends_with(".ssm_a") && !tensor.name.ends_with(".ssm_a.weight") { continue; }
		if tensor.name.starts_with("per_layer_token_embd") { println!("{} stays a hole of {} bytes", tensor.name, tensor.bytes); continue; }
		// Curl writes at the file's own position, so the bytes pass through no buffer here.
		let mut target = file.try_clone().expect("cannot share the output");
		target.seek(SeekFrom::Start(data + offset)).expect("cannot seek the output");
		let status = curl(&tensor.url, tensor.from, tensor.bytes).stdout(Stdio::from(target)).status().expect("curl is missing");
		let end = file.stream_position().expect("cannot read the output position");
		assert!(status.success() && end == data + offset + tensor.bytes, "{} ended at {end} and not at {}: {status}", tensor.name, data + offset + tensor.bytes);
		fetched += tensor.bytes;
	}
	println!("{} tensors of {blocks} blocks, {fetched} bytes fetched, types {kinds:?}", tensors.len());
}
