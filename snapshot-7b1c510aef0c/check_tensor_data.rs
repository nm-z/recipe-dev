use std::ffi::CString;
use std::fs::{self, File};
use std::io::{self, BufReader, Read, Seek, SeekFrom};
use std::path::Path;

#[repr(C)]
struct Mapping { base: u64, len: u64 }
#[repr(C)]
struct Tensor {
	name: u64, name_len: u64, dims: u64, ndim: u32, kind: u32,
	block: u32, block_bytes: u32, offset: u64, data: u64, bytes: u64,
}
unsafe extern "C" {
	fn file_map(path: *const i8) -> Mapping;
	fn file_unmap(base: u64, len: u64) -> i64;
	fn gguf_tensor_lookup(base: u64, len: u64, name: *const i8, out: *mut Tensor) -> i64;
}
struct Info { name: Vec<u8>, dims: Vec<u64>, kind: u32, offset: u64 }
struct Table { end: u64, start: u64, items: Vec<Info> }
fn u32_read<R: Read>(r: &mut R) -> io::Result<u32> { let mut b = [0; 4]; r.read_exact(&mut b)?; Ok(u32::from_le_bytes(b)) }
fn u64_read<R: Read>(r: &mut R) -> io::Result<u64> { let mut b = [0; 8]; r.read_exact(&mut b)?; Ok(u64::from_le_bytes(b)) }
fn string_read<R: Read>(r: &mut R) -> io::Result<Vec<u8>> {
	let n = usize::try_from(u64_read(r)?).map_err(|_| io::ErrorKind::InvalidData)?;
	if n > 16 << 20 { return Err(io::ErrorKind::InvalidData.into()); }
	let mut b = vec![0; n]; r.read_exact(&mut b)?; Ok(b)
}
fn skip<R: Read + Seek>(r: &mut R, kind: u32) -> io::Result<()> {
	let bytes = match kind {
		0 | 1 | 7 => 1, 2 | 3 => 2, 4 | 5 | 6 => 4, 10 | 11 | 12 => 8,
		8 => u64_read(r)?,
		9 => { let inner = u32_read(r)?; let n = u64_read(r)?; for _ in 0..n { skip(r, inner)?; } return Ok(()); }
		_ => return Err(io::ErrorKind::InvalidData.into()),
	};
	r.seek(SeekFrom::Current(i64::try_from(bytes).map_err(|_| io::ErrorKind::InvalidData)?))?; Ok(())
}
fn table(path: &Path) -> io::Result<Table> {
	let mut r = BufReader::new(File::open(path)?);
	if u32_read(&mut r)? != 0x46554747 || u32_read(&mut r)? != 3 { return Err(io::ErrorKind::InvalidData.into()); }
	let tensors = u64_read(&mut r)?; let metadata = u64_read(&mut r)?; let mut alignment = 32;
	for _ in 0..metadata {
		let key = string_read(&mut r)?; let kind = u32_read(&mut r)?;
		if key == b"general.alignment" && kind == 4 { alignment = u32_read(&mut r)? as u64; } else { skip(&mut r, kind)?; }
	}
	let mut items = Vec::new();
	for _ in 0..tensors {
		let name = string_read(&mut r)?; let n = u32_read(&mut r)?; let mut dims = Vec::new();
		for _ in 0..n { dims.push(u64_read(&mut r)?); }
		items.push(Info { name, dims, kind: u32_read(&mut r)?, offset: u64_read(&mut r)? });
	}
	let end = r.stream_position()?; let start = end + (alignment - end % alignment) % alignment;
	Ok(Table { end, start, items })
}
fn layout(kind: u32) -> io::Result<(u32, u32)> {
	Ok(match kind {
		0 => (1,4), 1 | 30 => (1,2), 2 | 20 => (32,18), 3 => (32,20), 6 => (32,22), 7 => (32,24), 8 => (32,34),
		10 => (256,84), 11 | 21 => (256,110), 12 => (256,144), 13 => (256,176), 14 => (256,210), 15 => (256,292),
		16 => (256,66), 17 => (256,74), 18 => (256,98), 19 => (256,50), 22 => (256,82), 23 => (256,136),
		24 => (1,1), 25 => (1,2), 26 => (1,4), 27 | 28 => (1,8), 29 => (256,56),
		_ => return Err(io::ErrorKind::InvalidData.into()),
	})
}
fn hex(bytes: &[u8]) -> String { bytes.iter().map(|b| format!("{b:02x}")).collect() }
fn read_at(path: &Path, offset: u64, count: usize) -> io::Result<Vec<u8>> {
	let mut f = File::open(path)?; f.seek(SeekFrom::Start(offset))?; let mut b = vec![0; count]; f.read_exact(&mut b)?; Ok(b)
}
fn valid(path: &Path, info: &Info, tab: &Table) -> io::Result<bool> {
	let path_z = CString::new(path.as_os_str().as_encoded_bytes()).unwrap(); let name_z = CString::new(info.name.clone()).unwrap();
	let map = unsafe { file_map(path_z.as_ptr()) };
	if (map.base as i64) < 0 { return Err(io::ErrorKind::Other.into()); }
	let mut desc: Tensor = unsafe { std::mem::zeroed() };
	let status = unsafe { gguf_tensor_lookup(map.base, map.len, name_z.as_ptr(), &mut desc) };
	let actual = desc.data.checked_sub(map.base).unwrap_or(u64::MAX); let expected = tab.start + info.offset;
	let dims_offset = desc.dims.checked_sub(map.base).unwrap_or(u64::MAX);
	let dims_safe = desc.ndim as usize == info.dims.len() && dims_offset.checked_add(desc.ndim as u64 * 8).is_some_and(|x| x <= map.len);
	let dims_equal = dims_safe && (0..desc.ndim as usize).all(|i| unsafe { (desc.dims as *const u8).add(i * 8).cast::<u64>().read_unaligned() } == info.dims[i]);
	let (block, block_bytes) = layout(info.kind)?;
	let elements = info.dims.iter().try_fold(1u64, |n, d| n.checked_mul(*d)).ok_or(io::ErrorKind::InvalidData)?;
	let byte_length = elements / block as u64 * block_bytes as u64;
	let descriptor_match = desc.kind == info.kind && desc.offset == info.offset && desc.block == block && desc.block_bytes == block_bytes && desc.bytes == byte_length && dims_equal;
	let pointer_safe = actual.checked_add(byte_length).is_some_and(|x| x <= map.len);
	let n = byte_length.min(32) as usize;
	let head = read_at(path, expected, n)?; let tail = read_at(path, expected + byte_length - n as u64, n)?;
	let head_match = pointer_safe && unsafe { std::slice::from_raw_parts(desc.data as *const u8, n) } == head;
	let tail_match = pointer_safe && unsafe { std::slice::from_raw_parts((desc.data + byte_length - n as u64) as *const u8, n) } == tail;
	let pass = status == 0 && actual == expected && descriptor_match && head_match && tail_match;
	println!("{} name={} status={} table_end={} data_start={} map=0x{:x} descriptor_data=0x{:x} expected_data=0x{:x} returned_file_offset={} expected_file_offset={} pointer_match={} descriptor_match={} head_match={} tail_match={} head8={} tail8={} type={} byte_length={}", path.file_name().unwrap().to_string_lossy(), String::from_utf8_lossy(&info.name), status, tab.end, tab.start, map.base, desc.data, map.base + expected, actual, expected, u8::from(actual == expected), u8::from(descriptor_match), u8::from(head_match), u8::from(tail_match), hex(&head[..head.len().min(8)]), hex(&tail[tail.len().saturating_sub(8)..]), desc.kind, desc.bytes);
	unsafe { file_unmap(map.base, map.len); } Ok(pass)
}
fn invalid(path: &Path) -> io::Result<bool> {
	let path_z = CString::new(path.as_os_str().as_encoded_bytes()).unwrap(); let name_z = CString::new("second").unwrap();
	let map = unsafe { file_map(path_z.as_ptr()) }; let mut desc: Tensor = unsafe { std::mem::zeroed() };
	let status = unsafe { gguf_tensor_lookup(map.base, map.len, name_z.as_ptr(), &mut desc) };
	println!("{} status={} descriptor_data={}", path.file_name().unwrap().to_string_lossy(), status, desc.data);
	unsafe { file_unmap(map.base, map.len); } Ok(status == -22 && desc.data == 0)
}
fn empty(path: &Path, tab: &Table) -> io::Result<bool> {
	let path_z = CString::new(path.as_os_str().as_encoded_bytes()).unwrap(); let name_z = CString::new("second").unwrap();
	let map = unsafe { file_map(path_z.as_ptr()) }; let mut desc: Tensor = unsafe { std::mem::zeroed() };
	let status = unsafe { gguf_tensor_lookup(map.base, map.len, name_z.as_ptr(), &mut desc) };
	println!("{} tensor_count=0 table_end={} data_start={} file_size={} missing_status={} descriptor_data={}", path.file_name().unwrap().to_string_lossy(), tab.end, tab.start, map.len, status, desc.data);
	unsafe { file_unmap(map.base, map.len); } Ok(tab.start <= map.len && status == -2 && desc.data == 0)
}
fn push32(b: &mut Vec<u8>, x: u32) { b.extend_from_slice(&x.to_le_bytes()); }
fn push64(b: &mut Vec<u8>, x: u64) { b.extend_from_slice(&x.to_le_bytes()); }
fn pushstr(b: &mut Vec<u8>, x: &[u8]) { push64(b, x.len() as u64); b.extend_from_slice(x); }
fn fixture(alignment: u32) -> (Vec<u8>, usize, usize, usize) {
	let mut b = b"GGUF".to_vec(); push32(&mut b, 3); push64(&mut b, 2); push64(&mut b, 1);
	pushstr(&mut b, b"general.alignment"); push32(&mut b, 4); let align_at = b.len(); push32(&mut b, alignment);
	pushstr(&mut b, b"first"); push32(&mut b, 1); push64(&mut b, 1); push32(&mut b, 0); push64(&mut b, 0);
	pushstr(&mut b, b"second"); push32(&mut b, 1); push64(&mut b, 1); push32(&mut b, 0);
	let offset_at = b.len(); push64(&mut b, alignment as u64); let table_end = b.len();
	let a = alignment as usize; b.resize(b.len() + (a - b.len() % a) % a, 0); let data_start = b.len();
	b.extend_from_slice(&1.0f32.to_le_bytes()); b.resize(data_start + a, 0); b.extend_from_slice(&2.0f32.to_le_bytes());
	(b, offset_at, table_end, align_at)
}
fn fixtures(root: &Path) -> io::Result<bool> {
	fs::create_dir_all(root)?; let mut pass = true;
	for a in [32, 24] { let p = root.join(format!("tensor-align{a}.gguf")); fs::write(&p, fixture(a).0)?; let t = table(&p)?; pass &= valid(&p, &t.items[1], &t)?; }
	let (mut b, offset_at, table_end, align_at) = fixture(24); b[offset_at..offset_at + 8].copy_from_slice(&1u64.to_le_bytes()); let p = root.join("tensor-offset1.gguf"); fs::write(&p, b)?; pass &= invalid(&p)?;
	let (mut b, _, _, _) = fixture(24); b.pop(); let p = root.join("tensor-payload-truncated.gguf"); fs::write(&p, b)?; pass &= invalid(&p)?;
	let (mut b, _, _, _) = fixture(24); b.truncate(table_end - 1); let p = root.join("tensor-table-truncated.gguf"); fs::write(&p, b)?; pass &= invalid(&p)?;
	for a in [0u32, 7] { let (mut b, _, _, _) = fixture(24); b[align_at..align_at+4].copy_from_slice(&a.to_le_bytes()); let p = root.join(format!("tensor-invalid-align{a}.gguf")); fs::write(&p, b)?; pass &= invalid(&p)?; }
	Ok(pass)
}
fn run() -> io::Result<bool> {
	let args: Vec<_> = std::env::args().skip(1).collect();
	if args[0] == "--fixtures" { fixtures(Path::new(&args[1])) }
	else if args[0] == "--samples" {
		let mut pass = true;
		for path in &args[1..] {
			let p = Path::new(path); let t = table(p)?;
			if t.items.is_empty() { pass &= empty(p, &t)?; }
			else { for index in [0, t.items.len()/2, t.items.len()-1] { pass &= valid(p, &t.items[index], &t)?; } }
		}
		Ok(pass)
	} else { let p = Path::new(&args[0]); let t = table(p)?; let item = t.items.iter().find(|x| x.name == args[1].as_bytes()).ok_or(io::ErrorKind::NotFound)?; valid(p, item, &t) }
}
fn main() { match run() { Ok(true) => {}, Ok(false) => std::process::exit(1), Err(e) => { eprintln!("{e}"); std::process::exit(2); } } }
