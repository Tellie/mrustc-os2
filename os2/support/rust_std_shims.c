/*
 * rust_std_shims.c - "executable shims" voor Rust-code met std die vanuit
 * een C-programma gebruikt wordt (bv. libclamav_rust.a in ClamAV).
 *
 * mrustc schrijft deze functies alleen in de C-code van een Rust-*programma*
 * (crate-type bin). Als main() in C staat, moeten ze ergens anders vandaan
 * komen: dit bestand. Inhoud gelijk aan wat mrustc 0.12.0 voor een std-bin
 * genereert (zie <prog>.exe.c), zonder main().
 *
 * Niet samen gebruiken met support/rust_c_shims.c (dat is voor no_std/alloc
 * zonder std).
 */
#include <stdint.h>
#include <setjmp.h>

/* paniek-afhandeling van mrustc (setjmp/longjmp) */
__thread jmp_buf *mrustc_panic_target;
__thread void *mrustc_panic_value;

/* geheugenbeheer: doorsturen naar std's standaard-allocator (System) */
extern int8_t *__rdl_alloc(uintptr_t size, uintptr_t align);
extern void __rdl_dealloc(int8_t *ptr, uintptr_t size, uintptr_t align);
extern int8_t *__rdl_realloc(int8_t *ptr, uintptr_t old_size, uintptr_t align, uintptr_t new_size);
extern int8_t *__rdl_alloc_zeroed(uintptr_t size, uintptr_t align);

int8_t *__rust_alloc(uintptr_t a0, uintptr_t a1) { return __rdl_alloc(a0, a1); }
void __rust_dealloc(int8_t *a0, uintptr_t a1, uintptr_t a2) { __rdl_dealloc(a0, a1, a2); }
int8_t *__rust_realloc(int8_t *a0, uintptr_t a1, uintptr_t a2, uintptr_t a3) { return __rdl_realloc(a0, a1, a2, a3); }
int8_t *__rust_alloc_zeroed(uintptr_t a0, uintptr_t a1) { return __rdl_alloc_zeroed(a0, a1); }

void __rust_no_alloc_shim_is_unstable_v2(void) {}
uint8_t __rust_alloc_error_handler_should_panic = 0;
uint8_t __rust_no_alloc_shim_is_unstable = 0;
uint8_t __rust_alloc_error_handler_should_panic_v2(void) { return 0; }

/* geheugen op: std::alloc::rust_oom(Layout) */
struct rust_layout { uintptr_t a, b; };
extern void ZRG2cD8std0_0_05alloc8rust_oom0g(struct rust_layout l);
void __rust_alloc_error_handler(uintptr_t s, uintptr_t a)
{
    struct rust_layout v;
    v.a = s;
    v.b = a;
    ZRG2cD8std0_0_05alloc8rust_oom0g(v);
}

/* #[panic_handler] van std */
extern uint32_t ZRG2cD8std0_0_09panicking19begin_panic_handler0g(uintptr_t payload);
uint32_t panic_impl(uintptr_t payload)
{
    return ZRG2cD8std0_0_09panicking19begin_panic_handler0g(payload);
}
