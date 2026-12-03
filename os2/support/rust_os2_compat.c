/*
 * rust_os2_compat.c - functies die Rust's std (via de libc-crate) gebruikt
 *                     maar die kLIBC/pthread-os2 niet (of anders) leveren.
 *
 * Wordt door het bouwscript als librust_os2.a in de uitvoermap gezet; de
 * libc-crate linkt ermee via #[link(name = "rust_os2")].
 */
/* f128 stubs below intentionally differ from gcc's _Float128 builtins */
#pragma GCC diagnostic ignored "-Wbuiltin-declaration-mismatch"
#define INCL_DOSPROCESS
#include <os2.h>
#include <errno.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/time.h>
#include <time.h>
#include <unistd.h>

/* ---- sched.h ------------------------------------------------------- */
int sched_yield(void)
{
    DosSleep(0);
    return 0;
}

/* ---- unistd.h ------------------------------------------------------ */
int fdatasync(int fd)
{
    return fsync(fd);
}

/* ---- sys/stat.h: futimens via futimes ------------------------------ */
#ifndef UTIME_NOW
#define UTIME_NOW  ((1L << 30) - 1L)
#define UTIME_OMIT ((1L << 30) - 2L)
#endif
int futimens(int fd, const struct timespec times[2])
{
    struct timeval tv[2];
    struct timeval now;
    int i;
    if (!times)
        return futimes(fd, NULL);
    gettimeofday(&now, NULL);
    for (i = 0; i < 2; i++) {
        if (times[i].tv_nsec == UTIME_NOW || times[i].tv_nsec == UTIME_OMIT) {
            /* OMIT is not possible with futimes(): use "now" as best effort */
            tv[i] = now;
        } else {
            tv[i].tv_sec = times[i].tv_sec;
            tv[i].tv_usec = times[i].tv_nsec / 1000;
        }
    }
    return futimes(fd, tv);
}

/* ---- random -------------------------------------------------------- */
void arc4random_buf(void *buf, size_t n);
int getentropy(void *buf, size_t len)
{
    if (len > 256) {
        errno = EIO;
        return -1;
    }
    arc4random_buf(buf, len);
    return 0;
}
long getrandom(void *buf, size_t len, unsigned int flags)
{
    (void)flags;
    arc4random_buf(buf, len);
    return (long)len;
}

/* ---- pthread-os2 has no thread names -------------------------------- */
int pthread_setname_np(void *thread, const char *name)
{
    (void)thread; (void)name;
    return 0;
}
int pthread_getname_np(void *thread, char *name, size_t len)
{
    (void)thread;
    if (len)
        name[0] = '\0';
    return 0;
}

/* ---- f128 math ------------------------------------------------------
 * std declares these for f128; OS/2 has no 128-bit float math. They are
 * only reached when a program really uses f128 math, so abort loudly.
 * f128 is passed as a 16-byte struct (mrustc's representation). */
typedef struct { uint32_t w[4]; } rust_f128;
static void f128_unsupported(const char *fn)
{
    fprintf(stderr, "Rust: %s (f128) wordt op OS/2 niet ondersteund\n", fn);
    abort();
}
#define F128_1(name) rust_f128 name(rust_f128 a) { (void)a; f128_unsupported(#name); return a; }
#define F128_2(name) rust_f128 name(rust_f128 a, rust_f128 b) { (void)b; f128_unsupported(#name); return a; }
F128_1(acosf128) F128_1(asinf128) F128_1(atanf128) F128_2(atan2f128)
F128_1(cbrtf128) F128_1(coshf128) F128_1(erff128) F128_1(erfcf128)
F128_1(expm1f128) F128_2(hypotf128) F128_1(log1pf128) F128_1(sinhf128)
F128_1(tanf128) F128_1(tanhf128) F128_1(tgammaf128)
rust_f128 lgammaf128_r(rust_f128 a, int *sign)
{
    (void)sign;
    f128_unsupported("lgammaf128_r");
    return a;
}
