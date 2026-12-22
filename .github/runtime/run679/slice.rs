//! Cuts a GGUF of whole layers out of byte ranges of a larger one:	slice SHARD1 HEADER OUT FIRST BLOB:START...
//! SHARD1 holds the metadata, HEADER the start of the file with the tensors, each BLOB the bytes from START on. Layers
//! FIRST and FIRST+1 become layers 0 and 1, a delta layer and a sparse attention, without the per-layer embedding.
use std::fs::File;
use std::io::{Read, Seek, SeekFrom, Write};

struct Reader { bytes: Vec<u8>, at: usize }
impl Reader {
	fn new(path: &str) -> Self { Self { bytes: std::fs::read(path).unwrap_or_else(|error| panic!("{path}: {error}")), at: 0 } }
	fn take(&mut self, count: usize) -> &[u8] { self.at += count; &self.bytes[self.at - count..self.at] }
	fn u32(&mut self) -> u32 { u32::from_le_bytes(self.take(4).try_into().unwrap()) }
	fn u64(&mut self) -> u64 { u64::from_le_bytes(self.take(8).try_into().unwrap()) }
	fn text(&mut self) -> String { let count = self.u64() as usize; String::from_utf8_lossy(self.take(count)).into_owned() }
	fn skip(&mut self, kind: u32) {
		match kind {
			0 | 1 | 7 => { self.take(1); }
			2 | 3 => { self.take(2); }
			4 | 5 | 6 => { self.take(4); }
			10 | 11 | 12 => { self.take(8); }
			8 => { self.text(); }
			9 => { let (kind, count) = (self.u32(), self.u64()); for _ in 0..count { self.skip(kind); } }
			_ => panic!("unknown value type {kind}"),
		}
	}
	/// The counts of tensors and keys.
	fn counts(&mut self) -> (u64, u64) { assert_eq!(self.take(4), b"GGUF"); self.u32(); (self.u64(), self.u64()) }
}
fn text(out: &mut Vec<u8>, value: &str) { out.extend_from_slice(&(value.len() as u64).to_le_bytes()); out.extend_from_slice(value.as_bytes()); }

fn main() {
	let words = std::env::args().skip(1).collect::<Vec<_>>();
	let first = words[3].parse::<usize>().unwrap();
	// The token budget of the indexer; the trained one unless this says otherwise.
	let budget = std::env::var("SLICE_BUDGET").map_or(2048u32, |value| value.parse().unwrap());
	let mut head = Reader::new(&words[0]);
	let (_, keys) = head.counts();
	let (mut metadata, mut kept) = (Vec::new(), 0u64);
	for _ in 0..keys {
		let start = head.at;
		let name = head.text();
		let kind = head.u32();
		head.skip(kind);
		let dropped = name.starts_with("split.") || name.contains(".ple.") || ["block_count", "full_attention_interval", "attention.compress_ratios", "attention.indexer.top_k", "embedding_length_per_layer_input"].iter().any(|key| name == format!("qwen4exp.{key}"));
		if dropped { println!("left out {name}"); } else { metadata.extend_from_slice(&head.bytes[start..head.at]); kept += 1; }
	}
	for (name, value) in [("qwen4exp.block_count", 2u32), ("qwen4exp.full_attention_interval", 2), ("qwen4exp.attention.indexer.top_k", budget)] {
		text(&mut metadata, name);
		metadata.extend_from_slice(&4u32.to_le_bytes());
		metadata.extend_from_slice(&value.to_le_bytes());
	}
	text(&mut metadata, "qwen4exp.attention.compress_ratios");
	metadata.extend_from_slice(&9u32.to_le_bytes());
	metadata.extend_from_slice(&5u32.to_le_bytes());
	metadata.extend_from_slice(&2u64.to_le_bytes());
	for ratio in [0i32, 4] { metadata.extend_from_slice(&ratio.to_le_bytes()); }

	let mut body = Reader::new(&words[1]);
	let (count, keys) = body.counts();
	for _ in 0..keys { body.text(); let kind = body.u32(); body.skip(kind); }
	let mut tensors = (0..count).map(|_| { let name = body.text(); let rank = body.u32(); let shape = (0..rank).map(|_| body.u64()).collect::<Vec<_>>(); (name, shape, body.u32(), body.u64()) }).collect::<Vec<_>>();
	let base = body.at.next_multiple_of(32) as u64;
	tensors.sort_by_key(|tensor| tensor.3);
	let (mut infos, mut pieces, mut at) = (Vec::new(), Vec::new(), 0u64);
	for pair in tensors.windows(2) {
		let (name, shape, kind, offset) = &pair[0];
		let name = match name.strip_prefix("blk.").and_then(|rest| rest.split_once('.')) {
			Some((layer, rest)) => match layer.parse::<usize>().unwrap().checked_sub(first) { Some(layer @ 0..=1) => format!("blk.{layer}.{rest}"), _ => continue },
			None if name == "token_embd.weight" || name.starts_with("output") => name.clone(),
			None => continue,
		};
		let bytes = pair[1].3 - offset;
		text(&mut infos, &name);
		infos.extend_from_slice(&(shape.len() as u32).to_le_bytes());
		for size in shape { infos.extend_from_slice(&size.to_le_bytes()); }
		infos.extend_from_slice(&kind.to_le_bytes());
		infos.extend_from_slice(&at.to_le_bytes());
		pieces.push((base + offset, bytes));
		at += bytes;
	}
	let mut out = File::create(&words[2]).unwrap();
	let mut header = b"GGUF".to_vec();
	header.extend_from_slice(&3u32.to_le_bytes());
	header.extend_from_slice(&(pieces.len() as u64).to_le_bytes());
	header.extend_from_slice(&(kept + 4).to_le_bytes());
	header.extend(metadata);
	header.extend(infos);
	while header.len() % 32 != 0 { header.push(0); }
	out.write_all(&header).unwrap();
	let blobs = words[4..].iter().map(|word| { let (path, start) = word.rsplit_once(':').unwrap(); (File::open(path).unwrap(), start.parse::<u64>().unwrap()) }).collect::<Vec<_>>();
	for (start, bytes) in &pieces {
		let (blob, from) = blobs.iter().find(|(blob, from)| from <= start && start + bytes <= from + blob.metadata().unwrap().len()).unwrap_or_else(|| panic!("no blob holds {start} to {}", start + bytes));
		let mut blob = blob;
		blob.seek(SeekFrom::Start(start - from)).unwrap();
		assert_eq!(std::io::copy(&mut blob.take(*bytes), &mut out).unwrap(), *bytes);
	}
	println!("{} tensors, {at} bytes, {} keys", pieces.len(), kept + 4);
}
