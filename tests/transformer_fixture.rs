use std::{collections::HashSet, fs, path::Path};

pub fn selected(mode: &str, op: &str) -> bool {
    mode == "positive" || mode == format!("negative-{op}") || mode == "negative-rmsnorm-legacy" && op == "rmsnorm"
}

pub fn validate(root: &Path, mode: &str) -> Result<Vec<String>, String> {
    if !["positive", "negative-rmsnorm", "negative-rmsnorm-legacy", "negative-rope", "negative-attention", "negative-add", "negative-silu"].contains(&mode) {
        return Err(format!("Unknown mode: {mode}"));
    }
    let list = fs::read_to_string(root.join("cases.txt")).map_err(|e| format!("Read cases.txt: {e}"))?;
    let mut cases = Vec::new();
    let mut seen = HashSet::new();
    let mut applicable = 0;
    for id in list.lines() {
        if id.is_empty() || !id.bytes().all(|c| c.is_ascii_alphanumeric() || c == b'-' || c == b'_') {
            return Err(format!("Invalid case ID: {id:?}"));
        }
        if !seen.insert(id) { return Err(format!("Duplicate case ID: {id}")); }
        let directory = root.join(id);
        let shape = fs::read_to_string(directory.join("shape.txt")).map_err(|e| format!("Read {id}/shape.txt: {e}"))?;
        let fields: Vec<_> = shape.split_whitespace().collect();
        if !(9..=10).contains(&fields.len()) { return Err(format!("{id}: expected 9 or 10 shape fields")); }
        let op = fields[0];
        if !["rmsnorm", "silu", "add", "attention", "rope"].contains(&op) { return Err(format!("{id}: unknown operation {op}")); }
        let numbers = fields[1..8].iter().map(|v| v.parse::<u32>()).collect::<Result<Vec<_>, _>>().map_err(|_| format!("{id}: dimensions must fit u32"))?;
        let (n,h,kv,d,tokens,channels,rd)=(numbers[0] as u64,numbers[1] as u64,numbers[2] as u64,numbers[3] as u64,numbers[4] as u64,numbers[5] as u64,numbers[6] as u64);
        let base = fields[8].parse::<f64>().map_err(|_| format!("{id}: invalid base"))?;
        if n == 0 || tokens == 0 || channels == 0 || !base.is_finite() || base <= 0.0 { return Err(format!("{id}: required dimensions and base must be positive")); }
        if fields.len() == 10 && !fields[9].parse::<f32>().map_err(|_| format!("{id}: invalid scalar"))?.is_finite() { return Err(format!("{id}: scalar must be finite")); }
        if op == "attention" || op == "rope" {
            if h == 0 || kv == 0 || d == 0 || h % kv != 0 || h.checked_mul(d) != Some(n) || (h+2*kv).checked_mul(d) != Some(channels) {
                return Err(format!("{id}: inconsistent attention dimensions"));
            }
            if op == "rope" && (rd == 0 || rd > d || rd % 2 != 0) { return Err(format!("{id}: invalid rotary dimension")); }
        } else {
            if tokens != 1 || channels != n { return Err(format!("{id}: inconsistent vector dimensions")); }
            if op == "silu" && fields.len() != 10 { return Err(format!("{id}: SiLU requires its reference scalar")); }
            exact_bytes(&directory.join("a.bin"), n)?;
            exact_bytes(&directory.join("b.bin"), n)?;
        }
        exact_bytes(&directory.join("input.bin"), channels.checked_mul(tokens).ok_or_else(|| format!("{id}: input extent overflow"))?)?;
        exact_bytes(&directory.join("recipe-output.bin"), n.checked_mul(tokens).ok_or_else(|| format!("{id}: output extent overflow"))?)?;
        if !directory.join("recipe-trace.log").is_file() { return Err(format!("{id}: missing reference trace")); }
        applicable += usize::from(selected(mode, op));
        cases.push(id.to_owned());
    }
    if cases.is_empty() || applicable == 0 { return Err("The selected suite contains no applicable cases".into()); }
    Ok(cases)
}
fn exact_bytes(path: &Path, values: u64) -> Result<(), String> {
    let bytes = values.checked_mul(4).ok_or_else(|| format!("{}: byte extent overflow",path.display()))?;
    let actual = fs::metadata(path).map_err(|e| format!("{}: {e}",path.display()))?.len();
    if actual != bytes { return Err(format!("{}: expected {bytes} bytes, found {actual}",path.display())); }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::sync::atomic::{AtomicUsize, Ordering};
    static NEXT: AtomicUsize = AtomicUsize::new(0);
    struct Fixture(std::path::PathBuf);
    impl Fixture {
        fn new() -> Self {
            let root=std::env::current_dir().unwrap().join("preflight-fixtures").join(format!("{}-{}",std::process::id(),NEXT.fetch_add(1,Ordering::Relaxed)));
            fs::create_dir_all(root.join("case")).unwrap();
            fs::write(root.join("cases.txt"),"case\n").unwrap();
            fs::write(root.join("case/shape.txt"),"rmsnorm 8 0 0 0 1 8 0 10000 0.125\n").unwrap();
            for name in ["a.bin","b.bin","input.bin","recipe-output.bin"] { fs::write(root.join("case").join(name),[0u8;32]).unwrap(); }
            fs::write(root.join("case/recipe-trace.log"),"").unwrap();
            Self(root)
        }
    }
    impl Drop for Fixture { fn drop(&mut self) { fs::remove_dir_all(&self.0).unwrap(); } }
    #[test] fn accepts_selected_vector_cases() { let f=Fixture::new(); for mode in ["positive","negative-rmsnorm","negative-rmsnorm-legacy"] {assert_eq!(validate(&f.0,mode).unwrap(),["case"]);} }
    #[test] fn rejects_unknown_and_inapplicable_modes() {let f=Fixture::new(); for mode in ["positve","negative-add",""] {assert!(validate(&f.0,mode).is_err());}}
    #[test] fn rejects_empty_duplicate_and_invalid_ids() {let f=Fixture::new();for text in ["","\n","case\ncase\n","../case\n"] {fs::write(f.0.join("cases.txt"),text).unwrap();assert!(validate(&f.0,"positive").is_err());}}
    #[test] fn rejects_bad_shapes() {let f=Fixture::new();for shape in ["unknown 8 0 0 0 1 8 0 10000", "rmsnorm 0 0 0 0 1 8 0 10000", "rmsnorm 4294967296 0 0 0 1 8 0 10000", "rmsnorm 8 0 0 0 1 8 0 NaN", "rmsnorm 8 0 0 0 1 8 0 10000 inf", "rmsnorm 8 0 0", "attention 8 3 2 4 1 28 0 10000", "rope 8 2 1 4 1 16 3 10000"] {fs::write(f.0.join("case/shape.txt"),shape).unwrap();assert!(validate(&f.0,"positive").is_err(),"{shape}");}}
    #[test] fn rejects_short_long_and_missing_inputs() {let f=Fixture::new();for length in [0,4,36] {fs::write(f.0.join("case/input.bin"),vec![0;length]).unwrap();assert!(validate(&f.0,"positive").is_err());}fs::remove_file(f.0.join("case/input.bin")).unwrap();assert!(validate(&f.0,"positive").is_err());}
}
