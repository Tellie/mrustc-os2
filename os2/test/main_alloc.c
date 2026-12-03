/* mrustc OS/2 test: alloc (Vec, String, format!, sort) vanuit C */
#include <stdio.h>
#include <stdint.h>
#include <stddef.h>
#include <string.h>

extern uint64_t rust_vec_sum_squares(uint32_t n);
extern void     rust_sort_u32(uint32_t *ptr, size_t len);
extern size_t   rust_greeting(const char *name, char *out, size_t out_len);

int main(void)
{
    int ok = 1;
    uint32_t a[] = { 42, 7, 1000, 3, 99, 7, 0 };
    char buf[128];
    size_t i, n;
    uint64_t s = rust_vec_sum_squares(1000);

    printf("rust_vec_sum_squares(1000) = %llu (verwacht 333833500)\n", (unsigned long long)s);
    ok &= (s == 333833500ULL);

    rust_sort_u32(a, sizeof(a) / sizeof(a[0]));
    printf("rust_sort_u32 =");
    for (i = 0; i < sizeof(a) / sizeof(a[0]); i++)
        printf(" %lu", (unsigned long)a[i]);
    printf("  (verwacht 0 3 7 7 42 99 1000)\n");
    ok &= (a[0] == 0 && a[1] == 3 && a[3] == 7 && a[6] == 1000);

    n = rust_greeting("OS/2", buf, sizeof(buf));
    printf("rust_greeting = \"%s\" (%lu)\n", buf, (unsigned long)n);
    ok &= (strcmp(buf, "Hallo OS/2, 10 tekens, 2^40 = 1099511627776") == 0);

    return ok ? 0 : 1;
}
