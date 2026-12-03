// alloc-test voor mrustc op OS/2: Vec, String, format! en sorteren
#![no_std]
#![crate_type = "rlib"]

extern crate alloc;

use alloc::string::String;
use alloc::vec::Vec;
use alloc::format;

/// Som van de kwadraten 1..=n, via een Vec
#[no_mangle]
pub extern "C" fn rust_vec_sum_squares(n: u32) -> u64 {
    let v: Vec<u64> = (1..=n as u64).map(|x| x * x).collect();
    v.iter().sum()
}

/// Sorteer een array (stable sort uit alloc, gebruikt een buffer)
#[no_mangle]
pub extern "C" fn rust_sort_u32(ptr: *mut u32, len: usize) {
    let s = unsafe { core::slice::from_raw_parts_mut(ptr, len) };
    let mut v: Vec<u32> = s.to_vec();
    v.sort();
    s.copy_from_slice(&v);
}

/// Bouw een String met format! en kopieer naar de C-buffer (met '\0').
/// Geeft de lengte terug (zonder '\0').
#[no_mangle]
pub extern "C" fn rust_greeting(name: *const u8, out: *mut u8, out_len: usize) -> usize {
    let mut n = 0;
    while unsafe { *name.add(n) } != 0 { n += 1; }
    let name = unsafe { core::slice::from_raw_parts(name, n) };
    let name = core::str::from_utf8(name).unwrap_or("?");

    let mut s = String::from("Hallo ");
    s.push_str(name);
    let s = format!("{s}, {} tekens, 2^40 = {}", s.chars().count(), 1u64 << 40);

    let bytes = s.as_bytes();
    let k = core::cmp::min(bytes.len(), out_len.saturating_sub(1));
    unsafe {
        core::ptr::copy_nonoverlapping(bytes.as_ptr(), out, k);
        *out.add(k) = 0;
    }
    k
}

#[panic_handler]
fn panic(_info: &core::panic::PanicInfo) -> ! {
    loop {}
}
