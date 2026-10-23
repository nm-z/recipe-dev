unsafe extern "C" {
    fn qwen_buffer_bytes(context: *const u8, index: u32) -> isize;
}
fn main() {
    let mut context = [0u8; 672];
    let mut cases = 0;
    let mut rejected = 0;
    for heads in [0u32, 1, 12, 32, (1<<29)-1, 1<<29, u32::MAX] {
        for capacity in [0u32, 1, 64, 32768, u32::MAX-1, u32::MAX] {
            context[44..48].copy_from_slice(&heads.to_le_bytes());
            context[328..332].copy_from_slice(&capacity.to_le_bytes());
            let exact = heads as u128*(capacity as u128+1)*4;
            let expected = if heads == 0 || capacity == 0 || exact > isize::MAX as u128 { -22 } else { exact as isize };
            let actual = unsafe { qwen_buffer_bytes(context.as_ptr(), 8) };
            assert_eq!(actual, expected, "heads={heads} capacity={capacity}");
            if actual > 0 {
                let last_denominator_end = (heads as u128*capacity as u128+heads as u128)*4;
                assert_eq!(last_denominator_end, actual as u128);
            }
            rejected += usize::from(actual == -22);
            cases += 1;
        }
    }
    println!("score_size_cases={cases} rejected={rejected} formula=heads*(capacity+1)*4 gpu_calls=0 allocations=0");
}
