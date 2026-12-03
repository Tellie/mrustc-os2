/*
 * rust_c_shims.c - C-kant voor Rust-code (mrustc) die als object in een
 *                  C-programma wordt gelinkt (zoals bij ClamAV).
 *
 * rustc/cargo genereren deze symbolen zelf bij een Rust-executable of
 * staticlib. Bij mrustc-rlibs die je in een C-programma linkt, moet de
 * C-kant ze leveren:
 *   - panic_impl                      (de #[panic_handler]-koppeling)
 *   - __rust_alloc / _dealloc / _realloc / _alloc_zeroed  (global allocator)
 *   - __rust_alloc_error_handler (+ _should_panic_v2)
 *   - __rust_no_alloc_shim_is_unstable_v2
 *   - mrustc_panic_target / mrustc_panic_value (TLS voor catch_unwind)
 *
 * Op OS/2 krijgen deze C-namen automatisch een '_' ervoor, wat precies is
 * wat de door mrustc gegenereerde code verwacht.
 */
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <stdio.h>
#include <setjmp.h>

/* malloc() levert op 32-bit minstens 8-byte uitlijning */
#define MIN_ALIGN 8

/* ---- mrustc panic state (TLS) ---------------------------------------
 * mrustc implements catch_unwind with setjmp/longjmp; these two variables
 * are normally emitted into the main executable by mrustc. */
__thread jmp_buf *mrustc_panic_target;
__thread void *mrustc_panic_value;

/* ---- panic ---------------------------------------------------------- */
void panic_impl(const void *info)
{
    (void)info;
    fputs("Rust panic!\n", stderr);
    abort();
}

/* ---- allocator ------------------------------------------------------ */
/* Grotere uitlijning: extra ruimte nemen en de originele pointer net voor
 * het uitgelijnde blok bewaren. */
static void *aligned_alloc_slow(size_t size, size_t align, int zero)
{
    size_t total = size + align + sizeof(void *);
    unsigned char *raw = zero ? calloc(1, total) : malloc(total);
    uintptr_t p;
    if (!raw)
        return NULL;
    p = ((uintptr_t)raw + sizeof(void *) + align - 1) & ~(uintptr_t)(align - 1);
    ((void **)p)[-1] = raw;
    return (void *)p;
}

void *__rust_alloc(size_t size, size_t align)
{
    if (align <= MIN_ALIGN)
        return malloc(size ? size : 1);
    return aligned_alloc_slow(size, align, 0);
}

void *__rust_alloc_zeroed(size_t size, size_t align)
{
    if (align <= MIN_ALIGN)
        return calloc(1, size ? size : 1);
    return aligned_alloc_slow(size, align, 1);
}

void __rust_dealloc(void *ptr, size_t size, size_t align)
{
    (void)size;
    if (!ptr)
        return;
    if (align <= MIN_ALIGN)
        free(ptr);
    else
        free(((void **)ptr)[-1]);
}

void *__rust_realloc(void *ptr, size_t old_size, size_t align, size_t new_size)
{
    void *n;
    if (align <= MIN_ALIGN)
        return realloc(ptr, new_size ? new_size : 1);
    n = aligned_alloc_slow(new_size, align, 0);
    if (n) {
        memcpy(n, ptr, old_size < new_size ? old_size : new_size);
        __rust_dealloc(ptr, old_size, align);
    }
    return n;
}

void __rust_alloc_error_handler(size_t size, size_t align)
{
    fprintf(stderr, "Rust: geheugen vol (%lu bytes, align %lu)\n",
            (unsigned long)size, (unsigned long)align);
    abort();
}

/* 0 = bij geheugen vol meteen afbreken (zoals Rust standaard doet) */
uint8_t __rust_alloc_error_handler_should_panic_v2(void)
{
    return 0;
}

/* Lege markering die rustc normaal zelf aanmaakt */
void __rust_no_alloc_shim_is_unstable_v2(void)
{
}
