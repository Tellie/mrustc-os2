/* mrustc OS/2 test: roept Rust-functies (libhello.rlib.o) aan vanuit C */
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
#include <stddef.h>

extern int32_t  rust_add(int32_t a, int32_t b);
extern uint64_t rust_sum(const uint32_t *ptr, size_t len);

/* mrustc maakt de koppeling naar #[panic_handler] alleen bij een Rust-
 * executable. Linken we Rust als object in een C-programma (zoals ClamAV
 * dat doet), dan leveren we deze zelf. */
void panic_impl(const void *info)
{
    (void)info;
    fputs("Rust panic!\n", stderr);
    abort();
}

int main(void)
{
    uint32_t v[] = { 1, 2, 3, 4000000000u };
    int32_t  a = rust_add(40, 2);
    uint64_t s = rust_sum(v, 4);

    printf("rust_add(40, 2)  = %ld (verwacht 42)\n", (long)a);
    printf("rust_sum(...)    = %llu (verwacht 4000000006)\n", (unsigned long long)s);
    return (a == 42 && s == 4000000006ULL) ? 0 : 1;
}
