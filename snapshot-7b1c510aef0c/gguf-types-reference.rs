use std::env;
use std::error::Error;
use std::fs::File;
use std::io::{self, BufReader, BufWriter, Read, Seek, SeekFrom, Write};
use std::path::Path;

fn read_u32<R: Read>(reader: &mut R) -> io::Result<u32> {
	let mut bytes = [0u8; 4];
	reader.read_exact(&mut bytes)?;
	Ok(u32::from_le_bytes(bytes))
}

fn read_u64<R: Read>(reader: &mut R) -> io::Result<u64> {
	let mut bytes = [0u8; 8];
	reader.read_exact(&mut bytes)?;
	Ok(u64::from_le_bytes(bytes))
}

fn skip_bytes<R: Seek>(reader: &mut R, count: u64) -> io::Result<()> {
	let offset = i64::try_from(count).map_err(|_| io::Error::new(io::ErrorKind::InvalidData, "length overflow"))?;
	reader.seek(SeekFrom::Current(offset))?;
	Ok(())
}

fn read_string<R: Read>(reader: &mut R) -> io::Result<Vec<u8>> {
	let count = usize::try_from(read_u64(reader)?).map_err(|_| io::Error::new(io::ErrorKind::InvalidData, "string length overflow"))?;
	if count > (16 << 20) {
		return Err(io::Error::new(io::ErrorKind::InvalidData, "string too long"));
	}
	let mut bytes = vec![0u8; count];
	reader.read_exact(&mut bytes)?;
	Ok(bytes)
}

fn skip_value<R: Read + Seek>(reader: &mut R, value_type: u32) -> io::Result<()> {
	match value_type {
		8 => {
			let length = read_u64(reader)?;
			skip_bytes(reader, length)?;
		}
		9 => {
			let element_type = read_u32(reader)?;
			let count = read_u64(reader)?;
			for _ in 0..count {
				skip_value(reader, element_type)?;
			}
		}
		0 | 1 | 7 => skip_bytes(reader, 1)?,
		2 | 3 => skip_bytes(reader, 2)?,
		4 | 5 | 6 => skip_bytes(reader, 4)?,
		10 | 11 | 12 => skip_bytes(reader, 8)?,
		_ => return Err(io::Error::new(io::ErrorKind::InvalidData, "invalid metadata type")),
	}
	Ok(())
}

fn run() -> Result<(), Box<dyn Error>> {
	let mut args = env::args().skip(1);
	let pattern = args.next().ok_or("missing pattern")?;
	if pattern != "." {
		return Err("comparison requires the all-tensors pattern".into());
	}
	let paths = args.collect::<Vec<_>>();
	if paths.is_empty() {
		return Err("missing GGUF path".into());
	}
	let stdout = io::stdout();
	let mut output = BufWriter::new(stdout.lock());
	for path in paths {
		let mut reader = BufReader::new(File::open(&path)?);
		let mut magic = [0u8; 4];
		reader.read_exact(&mut magic)?;
		if &magic != b"GGUF" || read_u32(&mut reader)? != 3 {
			return Err(format!("invalid GGUF header: {path}").into());
		}
		let tensor_count = read_u64(&mut reader)?;
		let metadata_count = read_u64(&mut reader)?;
		for _ in 0..metadata_count {
			let _key = read_string(&mut reader)?;
			let value_type = read_u32(&mut reader)?;
			skip_value(&mut reader, value_type)?;
		}
		let basename = Path::new(&path).file_name().ok_or("missing basename")?.to_string_lossy();
		for _ in 0..tensor_count {
			let name = String::from_utf8_lossy(&read_string(&mut reader)?).into_owned();
			let dimension_count = read_u32(&mut reader)?;
			if dimension_count > 64 {
				return Err("too many tensor dimensions".into());
			}
			let mut dimensions = Vec::with_capacity(dimension_count as usize);
			for _ in 0..dimension_count {
				dimensions.push(read_u64(&mut reader)?);
			}
			let tensor_type = read_u32(&mut reader)?;
			let offset = read_u64(&mut reader)?;
			let shape = format!("[{}]", dimensions.iter().map(u64::to_string).collect::<Vec<_>>().join(","));
			writeln!(output, "{basename} {name} {tensor_type} {shape} {offset}")?;
		}
	}
	output.flush()?;
	Ok(())
}

fn main() {
	if let Err(error) = run() {
		eprintln!("{error}");
		std::process::exit(1);
	}
}
