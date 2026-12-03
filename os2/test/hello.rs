// no_std-test voor mrustc op OS/2: twee C-functies uit Rust

#![no_std]
#![crate_type = "rlib"]

#[no_mangle]
pub extern "C" fn rust_add(a: i32, b: i32) -> i32 {
    a.wrapping_add(b)
}

#[no_mangle]
pub extern "C" fn rust_sum(ptr: *const u32, len: usize) -> u64 {
    let s = unsafe { core::slice::from_raw_parts(ptr, len) };
    s.iter().map(|&v| v as u64).sum()
}

#[panic_handler]
fn panic(_info: &core::panic::PanicInfo) -> ! {
    loop {}
}
