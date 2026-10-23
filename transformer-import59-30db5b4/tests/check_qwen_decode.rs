use std::ffi::{c_char, CString};
use std::time::Instant;
mod cuda_identity;

unsafe extern "C" {
    fn qwen_open(path: *const c_char, device: i32, capacity: u32, output: *mut usize) -> isize;
    fn qwen_step(model: usize, token: u32, logits: u32) -> i32;
    fn qwen_close(model: usize) -> i32;
}

fn ids(path: &str) -> Vec<u32> {
    std::fs::read_to_string(path).expect("read token IDs")
        .trim().trim_start_matches('[').trim_end_matches(']')
        .split(',').map(|s| s.trim().parse().expect("unsigned token ID")).collect()
}

unsafe fn field(model: usize, offset: usize) -> u32 {
    unsafe { std::ptr::read((model + offset) as *const u32) }
}

fn main() {
    let args: Vec<_> = std::env::args().collect();
    assert_eq!(args.len(), 4, "usage: check-qwen-decode MODEL PROMPT_IDS EXPECTED_IDS");
    let path = CString::new(args[1].as_str()).unwrap();
    let prompt = ids(&args[2]);
    let expected = ids(&args[3]);
    assert!(!prompt.is_empty() && expected.len() > 1);
    let capacity = u32::try_from(prompt.len() + expected.len()).unwrap();
    unsafe {
        let mut model = 0;
        let load = Instant::now();
        assert_eq!(qwen_open(path.as_ptr(), 0, capacity, &mut model), 0);
        cuda_identity::report();
        println!("model_open=0 load_seconds={:.6}", load.elapsed().as_secs_f64());
        let prefill = Instant::now();
        for (i, &token) in prompt.iter().enumerate() {
            let status = qwen_step(model, token, u32::from(i + 1 == prompt.len()));
            if status != 0 {
                let close = qwen_close(model);
                panic!("prefill index={i} status={status} close={close}");
            }
        }
        let prefill_seconds = prefill.elapsed().as_secs_f64();
        let mut actual = vec![field(model, 656)];
        let decode = Instant::now();
        for i in 1..expected.len() {
            let status = qwen_step(model, actual[i - 1], 1);
            if status != 0 {
                let close = qwen_close(model);
                panic!("decode index={i} status={status} close={close}");
            }
            actual.push(field(model, 656));
        }
        let decode_seconds = decode.elapsed().as_secs_f64();
        let position = field(model, 332);
        let vocab = field(model, 72) as usize;
        let logits = std::ptr::read((model + 648) as *const *const f32);
        let finite = std::slice::from_raw_parts(logits, vocab).iter().filter(|v| v.is_finite()).count();
        let closed = qwen_close(model);
        let mismatches = actual.iter().zip(&expected).filter(|(a,b)| a != b).count();
        println!("ids={actual:?}");
        println!("expected={expected:?}");
        println!("prompt_tokens={} generated_ids={} decode_steps={} position={position} mismatches={mismatches} finite_logits={finite} vocabulary={vocab} close={closed}", prompt.len(), actual.len(), actual.len() - 1);
        println!("prefill_seconds={prefill_seconds:.6} decode_seconds={decode_seconds:.6} pp_tok_s={:.6} decode_steps_per_second={:.6}", prompt.len() as f64 / prefill_seconds, (actual.len() - 1) as f64 / decode_seconds);
        assert_eq!(closed, 0);
        assert_eq!(position as usize, prompt.len() + expected.len() - 1);
        assert_eq!(finite, vocab);
        assert_eq!(mismatches, 0);
    }
}
