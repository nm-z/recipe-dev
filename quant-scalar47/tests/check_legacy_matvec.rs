mod cuda_identity;
unsafe extern "C" {
    fn cuda_check_add() -> usize;
    fn cuda_check_matvec(format: u32) -> usize;
}
fn main() {
    unsafe {
        assert_eq!(cuda_check_add(), 0);
        cuda_identity::report();
        assert_eq!(cuda_check_matvec(0), 0);
        assert_eq!(cuda_check_matvec(1), 0);
    }
    println!("legacy_add_mismatches=0 f32_rows=1024 q8_rows=1024 cols=4096 matvec_mismatches=0");
}
