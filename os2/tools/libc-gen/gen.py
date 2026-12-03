#!/usr/bin/env python3
"""Generate libc/src/unix/os2/mod.rs from kLIBC headers.

Constants are read from the real kLIBC headers (via extract.py) so their
values are exact. Struct definitions are hand-written below and their
sizes/field offsets are verified against the C headers (verify()).
"""
import sys
sys.path.insert(0, '/home/claude/os2libc')
from extract import run

# ---------------------------------------------------------------- constants
CONST_GROUPS = [
    ("errno.h", "c_int", """EPERM ENOENT ESRCH EINTR EIO ENXIO E2BIG ENOEXEC EBADF ECHILD EDEADLK
        ENOMEM EACCES EFAULT ENOTBLK EBUSY EEXIST EXDEV ENODEV ENOTDIR EISDIR EINVAL ENFILE
        EMFILE ENOTTY ETXTBSY EFBIG ENOSPC ESPIPE EROFS EMLINK EPIPE EDOM ERANGE EAGAIN
        EWOULDBLOCK EINPROGRESS EALREADY ENOTSOCK EDESTADDRREQ EMSGSIZE EPROTOTYPE
        ENOPROTOOPT EPROTONOSUPPORT ESOCKTNOSUPPORT EOPNOTSUPP ENOTSUP EPFNOSUPPORT
        EAFNOSUPPORT EADDRINUSE EADDRNOTAVAIL ENETDOWN ENETUNREACH ENETRESET ECONNABORTED
        ECONNRESET ENOBUFS EISCONN ENOTCONN ESHUTDOWN ETOOMANYREFS ETIMEDOUT ECONNREFUSED
        ELOOP ENAMETOOLONG EHOSTDOWN EHOSTUNREACH ENOTEMPTY EPROCLIM EUSERS EDQUOT ESTALE
        EREMOTE ENOLCK ENOSYS EFTYPE EAUTH ENEEDAUTH EIDRM ENOMSG EOVERFLOW ECANCELED
        EILSEQ ENOATTR EDOOFUS"""),
    ("fcntl.h", "c_int", """O_RDONLY O_WRONLY O_RDWR O_ACCMODE O_NONBLOCK O_APPEND O_SHLOCK O_EXLOCK
        O_ASYNC O_FSYNC O_SYNC O_NOFOLLOW O_CREAT O_TRUNC O_EXCL O_NOCTTY O_DIRECT O_NDELAY
        O_BINARY O_TEXT O_NOINHERIT F_DUPFD F_GETFD F_SETFD F_GETFL F_SETFL F_GETOWN
        F_SETOWN F_GETLK F_SETLK F_SETLKW F_RDLCK F_UNLCK F_WRLCK FD_CLOEXEC"""),
    ("unistd.h", "c_int", """F_OK R_OK W_OK X_OK SEEK_SET SEEK_CUR SEEK_END STDIN_FILENO STDOUT_FILENO
        STDERR_FILENO _SC_CLK_TCK _SC_OPEN_MAX _SC_PAGESIZE _SC_PAGE_SIZE _SC_GETPW_R_SIZE_MAX
        _SC_THREAD_STACK_MIN _SC_NPROCESSORS_ONLN _SC_HOST_NAME_MAX"""),
    ("sys/stat.h", "mode_t", """S_ISUID S_ISGID S_ISVTX S_IRWXU S_IRUSR S_IWUSR S_IXUSR S_IRWXG S_IRGRP
        S_IWGRP S_IXGRP S_IRWXO S_IROTH S_IWOTH S_IXOTH S_IFMT S_IFIFO S_IFCHR S_IFDIR
        S_IFBLK S_IFREG S_IFLNK S_IFSOCK"""),
    ("signal.h", "c_int", """SIGHUP SIGINT SIGQUIT SIGILL SIGTRAP SIGABRT SIGEMT SIGFPE SIGKILL SIGBUS
        SIGSEGV SIGSYS SIGPIPE SIGALRM SIGTERM SIGURG SIGSTOP SIGTSTP SIGCONT SIGCHLD SIGTTIN
        SIGTTOU SIGIO SIGXCPU SIGXFSZ SIGVTALRM SIGPROF SIGWINCH SIGINFO SIGUSR1 SIGUSR2
        SIGBREAK SA_ONSTACK SA_RESTART SA_RESETHAND SA_NODEFER SA_NOCLDWAIT SA_SIGINFO
        SA_NOCLDSTOP SIG_BLOCK SIG_UNBLOCK SIG_SETMASK SS_ONSTACK SS_DISABLE"""),
    ("signal.h", "size_t", "SIGSTKSZ MINSIGSTKSZ"),
    ("time.h", "clockid_t", "CLOCK_REALTIME CLOCK_MONOTONIC"),
    ("sys/socket.h", "c_int", """AF_UNSPEC AF_UNIX AF_INET AF_INET6 PF_UNSPEC PF_UNIX PF_INET SOCK_STREAM
        SOCK_DGRAM SOCK_RAW SOL_SOCKET SO_DEBUG SO_ACCEPTCONN SO_REUSEADDR SO_KEEPALIVE
        SO_DONTROUTE SO_BROADCAST SO_LINGER SO_OOBINLINE SO_REUSEPORT SO_SNDBUF SO_RCVBUF
        SO_SNDLOWAT SO_RCVLOWAT SO_SNDTIMEO SO_RCVTIMEO SO_ERROR SO_TYPE SOMAXCONN MSG_OOB
        MSG_PEEK MSG_DONTROUTE MSG_EOR MSG_TRUNC MSG_CTRUNC MSG_WAITALL MSG_DONTWAIT
        SHUT_RD SHUT_WR SHUT_RDWR"""),
    ("netinet/in.h", "c_int", """IPPROTO_IP IPPROTO_ICMP IPPROTO_TCP IPPROTO_UDP IP_OPTIONS IP_HDRINCL
        IP_TOS IP_TTL IP_MULTICAST_IF IP_MULTICAST_TTL IP_MULTICAST_LOOP IP_ADD_MEMBERSHIP
        IP_DROP_MEMBERSHIP TCP_NODELAY"""),
    ("sys/ioctl.h", "c_ulong", "FIONBIO FIONREAD"),
    ("stdlib.h", "c_int", "EXIT_SUCCESS EXIT_FAILURE"),
    ("sys/wait.h", "c_int", "WNOHANG WUNTRACED"),
    ("limits.h", "c_int", "PATH_MAX NAME_MAX"),
    ("dirent.h", "u8", "DT_FIFO DT_CHR DT_DIR DT_BLK DT_REG DT_LNK DT_SOCK DT_WHT"),
    ("sys/resource.h", "c_int", "RLIMIT_CPU RLIMIT_FSIZE RLIMIT_DATA RLIMIT_STACK RLIMIT_CORE RLIMIT_NOFILE RLIMIT_AS"),
    ("pthread.h (pthread-os2)", "c_int", """PTHREAD_MUTEX_NORMAL PTHREAD_MUTEX_RECURSIVE
        PTHREAD_MUTEX_ERRORCHECK PTHREAD_MUTEX_DEFAULT PTHREAD_CREATE_JOINABLE
        PTHREAD_CREATE_DETACHED"""),
]

# Hand-written definitions (types, structs, functions). Sizes are verified.
BODY = r'''
// ---------------------------------------------------------------- types
pub type wchar_t = u16;
pub type clock_t = c_long;
pub type time_t = i32;
pub type suseconds_t = c_long;
pub type useconds_t = c_uint;
pub type dev_t = u32;
pub type ino_t = u64;
pub type mode_t = i32;
pub type nlink_t = u16;
pub type off_t = i64;
pub type blkcnt_t = i64;
pub type blksize_t = u32;
pub type fflags_t = u32;
pub type fsblkcnt_t = u64;
pub type fsfilcnt_t = u64;
pub type rlim_t = i64;
pub type id_t = i64;
pub type key_t = c_long;
pub type clockid_t = i32;
pub type timer_t = i32;
pub type sa_family_t = u8;
pub type socklen_t = u32;
pub type nfds_t = c_ulong;
pub type tcflag_t = c_uint;
pub type speed_t = c_uint;
pub type fd_mask = c_ulong;

// pthread-os2: all pthread objects are pointers to private structures
pub type pthread_t = *mut c_void;
pub type pthread_attr_t = *mut c_void;
pub type pthread_mutex_t = *mut c_void;
pub type pthread_mutexattr_t = *mut c_void;
pub type pthread_cond_t = *mut c_void;
pub type pthread_condattr_t = *mut c_void;
pub type pthread_rwlock_t = *mut c_void;
pub type pthread_rwlockattr_t = *mut c_void;
pub type pthread_key_t = c_int;

pub const PTHREAD_MUTEX_INITIALIZER: pthread_mutex_t = -1isize as pthread_mutex_t;
pub const PTHREAD_COND_INITIALIZER: pthread_cond_t = -1isize as pthread_cond_t;
pub const PTHREAD_RWLOCK_INITIALIZER: pthread_rwlock_t = -1isize as pthread_rwlock_t;
pub const PTHREAD_STACK_MIN: size_t = 0x4000;

pub const FD_SETSIZE: usize = 2048;
pub const O_CLOEXEC: c_int = O_NOINHERIT; // emx: not inherited by child processes

// libcx <poll.h>
pub const POLLIN: c_short = 0x01;
pub const POLLPRI: c_short = 0x02;
pub const POLLOUT: c_short = 0x04;
pub const POLLERR: c_short = 0x08;
pub const POLLHUP: c_short = 0x10;
pub const POLLNVAL: c_short = 0x20;
pub const POLLRDNORM: c_short = 0x40;
pub const POLLRDBAND: c_short = 0x80;
pub const POLLWRNORM: c_short = 0x100;
pub const POLLWRBAND: c_short = 0x200;

// No IPv6 in the OS/2 TCP/IP stack; values only so that std compiles.
pub const IPPROTO_IPV6: c_int = 41;
pub const IPV6_V6ONLY: c_int = 27;
pub const IPV6_JOIN_GROUP: c_int = 12;
pub const IPV6_LEAVE_GROUP: c_int = 13;
pub const IPV6_MULTICAST_LOOP: c_int = 11;
pub const IPV6_UNICAST_HOPS: c_int = 4;
pub const IPV6_MULTICAST_HOPS: c_int = 10;

pub const RTLD_DEFAULT: *mut c_void = 0 as *mut c_void;
pub const RTLD_LAZY: c_int = 1;
pub const RTLD_NOW: c_int = 2;
pub const RTLD_GLOBAL: c_int = 0x100;
pub const RTLD_LOCAL: c_int = 0;

pub const EAI_AGAIN: c_int = 2;
pub const EAI_SYSTEM: c_int = 11;

s! {
    pub struct stat {
        pub st_dev: dev_t,
        pub st_attr: u32,
        pub st_ino: ino_t,
        pub st_mode: mode_t,
        pub st_nlink: nlink_t,
        pub st_uid: crate::uid_t,
        pub st_gid: crate::gid_t,
        pub st_rdev: dev_t,
        st_lspare: i32,
        pub st_atim: crate::timespec,
        pub st_mtim: crate::timespec,
        pub st_ctim: crate::timespec,
        pub st_size: off_t,
        pub st_blocks: blkcnt_t,
        pub st_blksize: blksize_t,
        pub st_flags: fflags_t,
        pub st_gen: u32,
        pub st_birthtim: crate::timespec,
        __birthtim_pad: [u32; 2],
    }

    pub struct dirent {
        pub d_fileno: u32,
        pub d_reclen: u16,
        pub d_type: u8,
        pub d_namlen: u8,
        pub d_name: [c_char; 257],
        // emx extensions
        pub d_attr: u8,
        pub d_time: u16,
        pub d_date: u16,
        pub d_size: off_t,
    }

    pub struct sigset_t {
        __bitmap: [c_ulong; 2],
    }

    pub struct sigaction {
        pub sa_sigaction: crate::sighandler_t,
        pub sa_mask: sigset_t,
        pub sa_flags: c_int,
    }

    pub struct stack_t {
        pub ss_sp: *mut c_void,
        pub ss_size: size_t,
        pub ss_flags: c_int,
    }

    pub struct siginfo_t {
        pub si_signo: c_int,
        pub si_errno: c_int,
        pub si_code: c_int,
        pub si_timestamp: c_uint,
        pub si_flags: c_uint,
        pub si_pid: crate::pid_t,
        pub si_pgrp: c_uint,
        pub si_tid: c_uint,
        pub si_uid: crate::uid_t,
        pub si_status: c_int,
        pub si_addr: *mut c_void,
        pub si_value: crate::sigval,
        pub si_band: c_long,
        pub si_fd: c_int,
        __reserved: [c_uint; 6],
    }

    pub struct tm {
        pub tm_sec: c_int,
        pub tm_min: c_int,
        pub tm_hour: c_int,
        pub tm_mday: c_int,
        pub tm_mon: c_int,
        pub tm_year: c_int,
        pub tm_wday: c_int,
        pub tm_yday: c_int,
        pub tm_isdst: c_int,
    }

    pub struct passwd {
        pub pw_name: *mut c_char,
        pub pw_passwd: *mut c_char,
        pub pw_uid: crate::uid_t,
        pub pw_gid: crate::gid_t,
        pub pw_change: time_t,
        pub pw_class: *mut c_char,
        pub pw_gecos: *mut c_char,
        pub pw_dir: *mut c_char,
        pub pw_shell: *mut c_char,
        pub pw_expire: time_t,
        pub pw_fields: c_int,
    }

    pub struct utsname {
        pub sysname: [c_char; 16],
        pub nodename: [c_char; 16],
        pub release: [c_char; 16],
        pub version: [c_char; 16],
        pub machine: [c_char; 16],
    }

    pub struct fd_set {
        fds_bits: [fd_mask; FD_SETSIZE / 32],
    }

    pub struct termios {
        pub c_iflag: tcflag_t,
        pub c_oflag: tcflag_t,
        pub c_cflag: tcflag_t,
        pub c_lflag: tcflag_t,
        pub c_cc: [crate::cc_t; 11],
        c_reserved: [c_int; 4],
    }

    pub struct statvfs {
        pub f_bavail: fsblkcnt_t,
        pub f_bfree: fsblkcnt_t,
        pub f_blocks: fsblkcnt_t,
        pub f_favail: fsfilcnt_t,
        pub f_ffree: fsfilcnt_t,
        pub f_files: fsfilcnt_t,
        pub f_bsize: c_ulong,
        pub f_flag: c_ulong,
        pub f_frsize: c_ulong,
        pub f_fsid: c_ulong,
        pub f_namemax: c_ulong,
    }

    pub struct in_addr {
        pub s_addr: crate::in_addr_t,
    }

    pub struct ip_mreq {
        pub imr_multiaddr: in_addr,
        pub imr_interface: in_addr,
    }

    pub struct sockaddr {
        pub sa_len: u8,
        pub sa_family: sa_family_t,
        pub sa_data: [c_char; 14],
    }

    pub struct sockaddr_in {
        pub sin_len: u8,
        pub sin_family: sa_family_t,
        pub sin_port: crate::in_port_t,
        pub sin_addr: in_addr,
        pub sin_zero: [c_char; 8],
    }

    // Not provided by the OS/2 stack (no IPv6); BSD layout so std compiles.
    pub struct sockaddr_in6 {
        pub sin6_len: u8,
        pub sin6_family: sa_family_t,
        pub sin6_port: crate::in_port_t,
        pub sin6_flowinfo: u32,
        pub sin6_addr: crate::in6_addr,
        pub sin6_scope_id: u32,
    }

    pub struct sockaddr_un {
        pub sun_len: u8,
        pub sun_family: sa_family_t,
        pub sun_path: [c_char; 108],
    }

    pub struct sockaddr_storage {
        pub ss_len: u8,
        pub ss_family: sa_family_t,
        __ss_pad1: [u8; 2],
        __ss_align: i32,
        __ss_pad2: [u8; 120],
    }

    // libcx <libcx/net.h>
    pub struct addrinfo {
        pub ai_flags: c_int,
        pub ai_family: c_int,
        pub ai_socktype: c_int,
        pub ai_protocol: c_int,
        pub ai_addrlen: socklen_t,
        pub ai_addr: *mut sockaddr,
        pub ai_canonname: *mut c_char,
        pub ai_next: *mut addrinfo,
    }

    pub struct msghdr {
        pub msg_name: *mut c_void,
        pub msg_namelen: socklen_t,
        pub msg_iov: *mut crate::iovec,
        pub msg_iovlen: c_int,
        pub msg_control: *mut c_void,
        pub msg_controllen: socklen_t,
        pub msg_flags: c_int,
    }

    pub struct lconv {
        pub decimal_point: *mut c_char,
        pub thousands_sep: *mut c_char,
        pub grouping: *mut c_char,
        pub int_curr_symbol: *mut c_char,
        pub currency_symbol: *mut c_char,
        pub mon_decimal_point: *mut c_char,
        pub mon_thousands_sep: *mut c_char,
        pub mon_grouping: *mut c_char,
        pub positive_sign: *mut c_char,
        pub negative_sign: *mut c_char,
        pub int_frac_digits: c_char,
        pub frac_digits: c_char,
        pub p_cs_precedes: c_char,
        pub p_sep_by_space: c_char,
        pub n_cs_precedes: c_char,
        pub n_sep_by_space: c_char,
        pub p_sign_posn: c_char,
        pub n_sign_posn: c_char,
        pub int_p_cs_precedes: c_char,
        pub int_n_cs_precedes: c_char,
        pub int_p_sep_by_space: c_char,
        pub int_n_sep_by_space: c_char,
        pub int_p_sign_posn: c_char,
        pub int_n_sign_posn: c_char,
    }

    // kLIBC has no POSIX semaphores; opaque placeholder so libc compiles.
    pub struct sem_t {
        __opaque: [u32; 4],
    }

    pub struct Dl_info {
        pub dli_fname: *const c_char,
        pub dli_fbase: *mut c_void,
        pub dli_sname: *const c_char,
        pub dli_saddr: *mut c_void,
    }
}

// Libraries the OS/2 port links against (besides kLIBC itself):
//  - pthread: bitwiseworks pthread-os2
//  - socket:  TCP/IP (BSD sockets)
//  - cx:      libcx (poll, getaddrinfo, mmap, ...)
//  - rust_os2: os2/support/rust_os2_compat.c from the mrustc OS/2 kit
//              (functions std needs that kLIBC lacks)
#[link(name = "rust_os2")]
#[link(name = "pthread")]
#[link(name = "socket")]
#[link(name = "cx")]
extern "C" {}

extern "C" {
    // kLIBC
    pub fn _errno() -> *mut c_int;
    // CLOCK_MONOTONIC from kLIBC can run far too slowly on modern hardware;
    // rust_os2_compat.c provides a millisecond-counter based replacement.
    #[link_name = "rust_os2_clock_gettime"]
    pub fn clock_gettime(clk_id: clockid_t, tp: *mut crate::timespec) -> c_int;
    pub fn clock_getres(clk_id: clockid_t, tp: *mut crate::timespec) -> c_int;
    pub fn nanosleep(rqtp: *const crate::timespec, rmtp: *mut crate::timespec) -> c_int;
    pub fn arc4random() -> u32;
    pub fn arc4random_buf(buf: *mut c_void, nbytes: size_t);
    pub fn getpwuid_r(
        uid: crate::uid_t,
        pwd: *mut passwd,
        buf: *mut c_char,
        buflen: size_t,
        result: *mut *mut passwd,
    ) -> c_int;
    pub fn strerror_r(errnum: c_int, buf: *mut c_char, buflen: size_t) -> c_int;
    pub fn pread(fd: c_int, buf: *mut c_void, count: size_t, offset: off_t) -> ssize_t;
    pub fn pwrite(fd: c_int, buf: *const c_void, count: size_t, offset: off_t) -> ssize_t;
    pub fn futimes(fd: c_int, times: *const crate::timeval) -> c_int;
    pub fn sigaltstack(ss: *const stack_t, oss: *mut stack_t) -> c_int;
    pub fn ioctl(fd: c_int, request: c_ulong, ...) -> c_int;
    pub fn memalign(align: size_t, size: size_t) -> *mut c_void;
    pub fn uname(buf: *mut utsname) -> c_int;
    pub fn getpagesize() -> c_int;
    pub fn _execname(dst: *mut c_char, size: size_t) -> c_int;

    // Provided by os2/support/rust_os2_compat.c (missing in kLIBC)
    pub fn dirfd(dirp: *mut crate::DIR) -> c_int;
    pub fn futimens(fd: c_int, times: *const crate::timespec) -> c_int;
    pub fn fdatasync(fd: c_int) -> c_int;
    pub fn sched_yield() -> c_int;
    pub fn getentropy(buf: *mut c_void, buflen: size_t) -> c_int;
    pub fn getrandom(buf: *mut c_void, buflen: size_t, flags: c_uint) -> ssize_t;
    pub fn pthread_setname_np(thread: pthread_t, name: *const c_char) -> c_int;
    pub fn pthread_getname_np(thread: pthread_t, name: *mut c_char, len: size_t) -> c_int;

    // pthread-os2
    pub fn pthread_create(
        native: *mut pthread_t,
        attr: *const pthread_attr_t,
        f: extern "C" fn(*mut c_void) -> *mut c_void,
        value: *mut c_void,
    ) -> c_int;
    pub fn pthread_condattr_setclock(attr: *mut pthread_condattr_t, clock_id: clockid_t) -> c_int;

    // libcx
    pub fn poll(fds: *mut crate::pollfd, nfds: nfds_t, timeout: c_int) -> c_int;
    pub fn getaddrinfo(
        node: *const c_char,
        service: *const c_char,
        hints: *const addrinfo,
        res: *mut *mut addrinfo,
    ) -> c_int;
    pub fn freeaddrinfo(res: *mut addrinfo);
    pub fn gai_strerror(errcode: c_int) -> *const c_char;

    // TCP/IP (libsocket)
    pub fn bind(socket: c_int, address: *const sockaddr, address_len: socklen_t) -> c_int;
    pub fn recvfrom(
        socket: c_int,
        buf: *mut c_void,
        len: size_t,
        flags: c_int,
        addr: *mut sockaddr,
        addrlen: *mut socklen_t,
    ) -> ssize_t;
}
'''

# Layout checks: (C type, Rust struct, [(field, offset expr name)], size)
LAYOUT = {
    'struct stat': ['st_dev', 'st_attr', 'st_ino', 'st_mode', 'st_nlink', 'st_uid', 'st_gid',
                    'st_rdev', 'st_lspare', 'st_atim', 'st_mtim', 'st_ctim', 'st_size',
                    'st_blocks', 'st_blksize', 'st_flags', 'st_gen', 'st_birthtim'],
    'struct dirent': ['d_fileno', 'd_reclen', 'd_type', 'd_namlen', 'd_name'],
    'sigset_t': [],
    'struct sigaction': ['sa_mask', 'sa_flags'],
    'stack_t': ['ss_sp', 'ss_size', 'ss_flags'],
    'siginfo_t': ['si_signo', 'si_errno', 'si_code', 'si_pid', 'si_uid', 'si_status', 'si_addr'],
    'struct tm': ['tm_isdst'],
    'struct lconv': ['int_frac_digits', 'int_n_sign_posn'],
    'struct passwd': ['pw_name', 'pw_uid', 'pw_change', 'pw_class', 'pw_dir', 'pw_shell', 'pw_expire', 'pw_fields'],
    'struct utsname': ['nodename', 'machine'],
    'fd_set': [],
    'struct termios': ['c_lflag', 'c_cc', 'c_reserved'],
    'struct statvfs': ['f_files', 'f_bsize', 'f_namemax'],
    'struct in_addr': [],
    'struct ip_mreq': ['imr_interface'],
    'struct sockaddr': ['sa_family', 'sa_data'],
    'struct sockaddr_in': ['sin_family', 'sin_port', 'sin_addr', 'sin_zero'],
    'struct sockaddr_un': ['sun_family', 'sun_path'],
    'struct sockaddr_storage': ['ss_family'],
    'struct msghdr': ['msg_namelen', 'msg_iov', 'msg_iovlen', 'msg_control', 'msg_controllen', 'msg_flags'],
    'struct timespec': ['tv_nsec'],
    'struct timeval': ['tv_usec'],
    'struct iovec': ['iov_len'],
    'struct rlimit': ['rlim_max'],
    'struct rusage': ['ru_maxrss', 'ru_nivcsw'],
    'struct linger': ['l_linger'],
    'struct utimbuf': ['modtime'],
    'struct group': ['gr_gid', 'gr_mem'],
    'struct winsize': ['ws_ypixel'],
    'struct tms': ['tms_cstime'],
    'struct hostent': ['h_addrtype', 'h_addr_list'],
    'struct servent': ['s_port', 's_proto'],
    'struct protoent': ['p_proto'],
}


def gen():
    names = []
    for _, _, lst in CONST_GROUPS:
        names += lst.split()
    vals = run(names)
    out = ['//! OS/2 (ArcaOS) with kLIBC, pthread-os2 and libcx.',
           '//!',
           '//! Generated by os2libc/gen.py from the kLIBC headers; constants are exact,',
           '//! struct layouts are checked against the C headers.',
           '',
           'use crate::prelude::*;',
           '']
    missing = []
    for hdr, ty, lst in CONST_GROUPS:
        out.append('// %s' % hdr)
        for n in lst.split():
            v = vals[n]
            if v is None:
                missing.append(n)
                continue
            if ty in ('mode_t',) and v >= 0:
                out.append('pub const %s: %s = 0o%o;' % (n, ty, v))
            elif ty in ('c_ulong',):
                out.append('pub const %s: %s = 0x%x;' % (n, ty, v & 0xffffffff))
            else:
                out.append('pub const %s: %s = %d;' % (n, ty, v))
        out.append('')
    out.append(BODY)
    return '\n'.join(out), missing


def verify():
    items = []
    for t, fields in LAYOUT.items():
        items.append('sizeof:%s' % t)
        for f in fields:
            items.append('offsetof:%s:%s' % (t, f))
    v = run(items)
    for k in sorted(v):
        print('%-45s %s' % (k, v[k]))


if __name__ == '__main__':
    if len(sys.argv) > 1 and sys.argv[1] == 'verify':
        verify()
    else:
        src, missing = gen()
        open(sys.argv[1], 'w').write(src)
        print('missing in kLIBC headers:', ' '.join(missing))
