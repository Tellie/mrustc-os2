// Diagnose voor std op OS/2: tijd/sleep en de pthread-aanroepen die std
// gebruikt. Print ruwe returncodes zodat afwijkingen zichtbaar worden.
extern crate libc;

use std::cell::Cell;
use std::mem::MaybeUninit;
use std::sync::atomic::{AtomicI32, AtomicU32, Ordering};
use std::time::{Duration, Instant};

extern "C" {
    // os2/support/rust_os2_compat.c
    fn rust_os2_diag_timer(tmr_freq: *mut u32, tmr_ticks: *mut u64, ms_count: *mut u32);
}

thread_local! {
    static TL: Cell<u32> = Cell::new(1);
}
static CHILD_TL: AtomicU32 = AtomicU32::new(0);
static CHILD_SETSPEC: AtomicI32 = AtomicI32::new(-1);
static KEY: AtomicU32 = AtomicU32::new(0);

extern "C" fn child_plain(arg: *mut libc::c_void) -> *mut libc::c_void {
    unsafe { *(arg as *mut u32) = 42 };
    arg
}
extern "C" fn child_tls(_arg: *mut libc::c_void) -> *mut libc::c_void {
    CHILD_TL.store(TL.with(|v| v.get()), Ordering::SeqCst);
    let r = unsafe { libc::pthread_setspecific(KEY.load(Ordering::SeqCst) as libc::pthread_key_t, 0x55 as *const _) };
    CHILD_SETSPEC.store(r, Ordering::SeqCst);
    std::ptr::null_mut()
}

fn ts_ns(t: &libc::timespec) -> i64 {
    t.tv_sec as i64 * 1_000_000_000 + t.tv_nsec as i64
}

fn main() {
    println!("== Duration");
    let d = Duration::from_millis(50);
    println!("  from_millis(50): secs={} nanos={} as_nanos={}", d.as_secs(), d.subsec_nanos(), d.as_nanos());
    let d2 = Duration::new(0, 50_000_000);
    println!("  new(0,50e6):     secs={} nanos={}", d2.as_secs(), d2.subsec_nanos());
    println!("  gelijk: {}", d == d2);

    println!("== clock_gettime + nanosleep (direct via libc)");
    unsafe {
        let mut t0: libc::timespec = std::mem::zeroed();
        let mut t1: libc::timespec = std::mem::zeroed();
        let r0 = libc::clock_gettime(libc::CLOCK_MONOTONIC, &mut t0);
        let mut req = libc::timespec { tv_sec: 0, tv_nsec: 50_000_000 };
        let rs = libc::nanosleep(&req, &mut req);
        let r1 = libc::clock_gettime(libc::CLOCK_MONOTONIC, &mut t1);
        println!("  rc: gettime={} nanosleep={} gettime={}", r0, rs, r1);
        println!("  t0 = {}s {}ns", t0.tv_sec, t0.tv_nsec);
        println!("  t1 = {}s {}ns", t1.tv_sec, t1.tv_nsec);
        println!("  verschil = {} us (verwacht ~50000)", (ts_ns(&t1) - ts_ns(&t0)) / 1000);
    }

    println!("== OS/2-timers rond nanosleep(50ms)");
    unsafe {
        let (mut f0, mut t0, mut m0) = (0u32, 0u64, 0u32);
        let (mut f1, mut t1, mut m1) = (0u32, 0u64, 0u32);
        rust_os2_diag_timer(&mut f0, &mut t0, &mut m0);
        let mut req = libc::timespec { tv_sec: 0, tv_nsec: 50_000_000 };
        libc::nanosleep(&req, &mut req);
        rust_os2_diag_timer(&mut f1, &mut t1, &mut m1);
        println!("  DosTmrQueryFreq = {} Hz", f0);
        println!("  DosTmrQueryTime: {} -> {} (verschil {} ticks)", t0, t1, t1.wrapping_sub(t0));
        println!("  QSV_MS_COUNT:    {} -> {} (verschil {} ms, verwacht ~50)", m0, m1, m1.wrapping_sub(m0));
    }

    println!("== Instant + thread::sleep");
    let a = Instant::now();
    std::thread::sleep(Duration::from_millis(50));
    let b = Instant::now();
    println!("  elapsed = {:?}", b.duration_since(a));
    println!("  a={:?}", a);
    println!("  b={:?}", b);

    println!("== pthread (zoals std ze aanroept)");
    unsafe {
        let mut attr: MaybeUninit<libc::pthread_attr_t> = MaybeUninit::uninit();
        println!("  pthread_attr_init        = {}", libc::pthread_attr_init(attr.as_mut_ptr()));
        println!("  attr-waarde              = {:p}", *attr.as_ptr());
        println!("  pthread_attr_setstacksize(2 MiB) = {}", libc::pthread_attr_setstacksize(attr.as_mut_ptr(), 2 << 20));
        println!("  pthread_attr_destroy     = {}", libc::pthread_attr_destroy(attr.as_mut_ptr()));

        let mut ca: MaybeUninit<libc::pthread_condattr_t> = MaybeUninit::uninit();
        println!("  pthread_condattr_init    = {}", libc::pthread_condattr_init(ca.as_mut_ptr()));
        println!("  condattr_setclock(MONO={}) = {}", libc::CLOCK_MONOTONIC, libc::pthread_condattr_setclock(ca.as_mut_ptr(), libc::CLOCK_MONOTONIC));
        println!("  condattr_setclock(REAL={}) = {}", libc::CLOCK_REALTIME, libc::pthread_condattr_setclock(ca.as_mut_ptr(), libc::CLOCK_REALTIME));
        let mut cv: MaybeUninit<libc::pthread_cond_t> = MaybeUninit::uninit();
        println!("  pthread_cond_init        = {}", libc::pthread_cond_init(cv.as_mut_ptr(), ca.as_ptr()));
        println!("  pthread_cond_signal      = {}", libc::pthread_cond_signal(cv.as_mut_ptr()));
        println!("  pthread_cond_destroy     = {}", libc::pthread_cond_destroy(cv.as_mut_ptr()));
        println!("  pthread_condattr_destroy = {}", libc::pthread_condattr_destroy(ca.as_mut_ptr()));

        let mut ma: MaybeUninit<libc::pthread_mutexattr_t> = MaybeUninit::uninit();
        println!("  pthread_mutexattr_init   = {}", libc::pthread_mutexattr_init(ma.as_mut_ptr()));
        println!("  mutexattr_settype(NORMAL={}) = {}", libc::PTHREAD_MUTEX_NORMAL, libc::pthread_mutexattr_settype(ma.as_mut_ptr(), libc::PTHREAD_MUTEX_NORMAL));
        let mut m: MaybeUninit<libc::pthread_mutex_t> = MaybeUninit::uninit();
        println!("  pthread_mutex_init       = {}", libc::pthread_mutex_init(m.as_mut_ptr(), ma.as_ptr()));
        println!("  pthread_mutex_lock       = {}", libc::pthread_mutex_lock(m.as_mut_ptr()));
        println!("  pthread_mutex_trylock    = {} (verwacht 16=EBUSY)", libc::pthread_mutex_trylock(m.as_mut_ptr()));
        println!("  pthread_mutex_unlock     = {}", libc::pthread_mutex_unlock(m.as_mut_ptr()));
        println!("  pthread_mutex_destroy    = {}", libc::pthread_mutex_destroy(m.as_mut_ptr()));
        println!("  pthread_mutexattr_destroy= {}", libc::pthread_mutexattr_destroy(ma.as_mut_ptr()));

        let mut sm: libc::pthread_mutex_t = libc::PTHREAD_MUTEX_INITIALIZER;
        println!("  mutex_destroy(ongebruikte INITIALIZER) = {} (22 = EINVAL; std accepteert dat nu)", libc::pthread_mutex_destroy(&mut sm));

        let mut key: libc::pthread_key_t = 0;
        println!("  pthread_key_create       = {} (key={})", libc::pthread_key_create(&mut key, None), key);
        println!("  pthread_key_delete       = {}", libc::pthread_key_delete(key));
        println!("  pthread_setspecific      = {}", libc::pthread_setspecific(key, 0x1234 as *const _));
        println!("  pthread_getspecific      = {:p}", libc::pthread_getspecific(key));
    }

    println!("== ruwe pthread_create + join");
    unsafe {
        let mut val: u32 = 0;
        let mut t: libc::pthread_t = std::mem::zeroed();
        let rc = libc::pthread_create(&mut t, std::ptr::null(), child_plain, &mut val as *mut u32 as *mut _);
        println!("  pthread_create = {}", rc);
        let rj = libc::pthread_join(t, std::ptr::null_mut());
        println!("  pthread_join   = {}  (waarde uit thread = {}, verwacht 42)", rj, val);
    }

    println!("== thread_local! en pthread-keys in een tweede thread");
    TL.with(|v| v.set(7));
    unsafe {
        let mut key: libc::pthread_key_t = 0;
        println!("  pthread_key_create = {} (key={})", libc::pthread_key_create(&mut key, None), key);
        KEY.store(key as u32, Ordering::SeqCst);
        let mut t: libc::pthread_t = std::mem::zeroed();
        let rc = libc::pthread_create(&mut t, std::ptr::null(), child_tls, std::ptr::null_mut());
        let rj = libc::pthread_join(t, std::ptr::null_mut());
        println!("  create={} join={}", rc, rj);
    }
    println!("  thread_local in hoofdthread = {} (gezet op 7)", TL.with(|v| v.get()));
    println!("  thread_local in 2e thread   = {} (verwacht 1; 7 = TLS wordt GEDEELD)", CHILD_TL.load(Ordering::SeqCst));
    println!("  pthread_setspecific in 2e thread = {} (verwacht 0)", CHILD_SETSPEC.load(Ordering::SeqCst));

    println!("== thread::spawn");
    let h = std::thread::spawn(|| {
        println!("  (kind-thread draait)");
        42
    });
    println!("  spawn gelukt, nu join");
    println!("  join = {:?}", h.join());
    println!("klaar");
}
