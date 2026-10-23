unsafe extern "C" { fn qwen_buffer_bytes(context: *const u8, index: u32) -> isize; }
fn main() {
    let mut context = [0u8; 672];
    let (mut cases, mut rejected, mut layouts) = (0, 0, 0);
    for heads in [0u32,1,12,32,(1<<28)-1,1<<28,(1<<28)+1,u32::MAX] {
        for capacity in [0u32,1,64,32768,u32::MAX-1,u32::MAX] {
            context[44..48].copy_from_slice(&heads.to_le_bytes());
            context[328..332].copy_from_slice(&capacity.to_le_bytes());
            let exact = heads as u128*(2*capacity as u128+1)*4;
            let expected = if heads==0 || capacity==0 || exact>isize::MAX as u128 {-22} else {exact as isize};
            let actual = unsafe {qwen_buffer_bytes(context.as_ptr(),8)};
            assert_eq!(actual,expected,"heads={heads} capacity={capacity}");
            if actual>0 {
                for tokens in [1,capacity] {
                    for key_tile in [1u32,6,7,33,capacity,u32::MAX] {
                        let tiles=(tokens as u128).div_ceil(key_tile as u128);
                        let used=heads as u128*(tokens as u128+tiles+1)*4;
                        assert!(used<=actual as u128);
                        layouts+=1;
                    }
                }
            }
            rejected+=usize::from(actual==-22);
            cases+=1;
        }
    }
    let example=4u128*12*(17+17u128.div_ceil(6)+1);
    assert_eq!(example,1008);
    println!("score_size_cases={cases} rejected={rejected} planned_layout_cases={layouts} reserve=heads*(2*capacity+1)*4 example_bytes={example} gpu_calls=0 allocations=0");
}
