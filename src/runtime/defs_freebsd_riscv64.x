// created by cgo -cdefs and then converted to Go
// cgo -cdefs defs_freebsd.go

// X 0.0.1 — src/runtime/defs_freebsd_riscv64.x
module runtime

import unsafe

const NBBY = 0x8

const CTL_MAXNAME = 0x18

const CPU_LEVEL_WHICH = 0x3

const CPU_WHICH_PID = 0x2

const EINTR = 0x4

const EFAULT = 0xe

const EAGAIN = 0x23

const ETIMEDOUT = 0x3c

const O_WRONLY_inner = 0x1

const O_NONBLOCK = 0x4

const O_CREAT_inner = 0x200

const O_TRUNC_inner = 0x400

const O_CLOEXEC = 0x100000

const PROT_NONE = 0x0

const PROT_READ = 0x1

const PROT_WRITE = 0x2

const PROT_EXEC = 0x4

const MAP_ANON_inner = 0x1000

const MAP_SHARED = 0x1

const MAP_PRIVATE_inner = 0x2

const MAP_FIXED_inner = 0x10

const MADV_DONTNEED = 0x4

const MADV_FREE = 0x5

const SA_SIGINFO = 0x40

const SA_RESTART = 0x2

const SA_ONSTACK = 0x1

const CLOCK_MONOTONIC = 0x4

const CLOCK_REALTIME = 0x0

const UMTX_OP_WAIT_UINT = 0xb

const UMTX_OP_WAIT_UINT_PRIVATE = 0xf

const UMTX_OP_WAKE = 0x3

const UMTX_OP_WAKE_PRIVATE = 0x10

const SIGHUP = 0x1

const SIGINT = 0x2

const SIGQUIT = 0x3

const SIGILL = 0x4

const SIGTRAP = 0x5

const SIGABRT = 0x6

const SIGEMT = 0x7

const SIGFPE = 0x8

const SIGKILL = 0x9

const SIGBUS = 0xa

const SIGSEGV = 0xb

const SIGSYS = 0xc

const SIGPIPE = 0xd

const SIGALRM = 0xe

const SIGTERM = 0xf

const SIGURG = 0x10

const SIGSTOP = 0x11

const SIGTSTP = 0x12

const SIGCONT = 0x13

const SIGCHLD = 0x14

const SIGTTIN = 0x15

const SIGTTOU = 0x16

const SIGIO = 0x17

const SIGXCPU = 0x18

const SIGXFSZ = 0x19

const SIGVTALRM = 0x1a

const SIGPROF = 0x1b

const SIGWINCH = 0x1c

const SIGINFO = 0x1d

const SIGUSR1 = 0x1e

const SIGUSR2 = 0x1f

const FPE_INTDIV = 0x2

const FPE_INTOVF = 0x1

const FPE_FLTDIV = 0x3

const FPE_FLTOVF = 0x4

const FPE_FLTUND = 0x5

const FPE_FLTRES = 0x6

const FPE_FLTINV = 0x7

const FPE_FLTSUB = 0x8

const BUS_ADRALN = 0x1

const BUS_ADRERR = 0x2

const BUS_OBJERR = 0x3

const SEGV_MAPERR = 0x1

const SEGV_ACCERR = 0x2

const ITIMER_REAL = 0x0

const ITIMER_VIRTUAL = 0x1

const ITIMER_PROF = 0x2

const EV_ADD = 0x1

const EV_DELETE = 0x2

const EV_ENABLE = 0x4

const EV_DISABLE = 0x8

const EV_CLEAR = 0x20

const EV_RECEIPT = 0x40

const EV_ERROR = 0x4000

const EV_EOF = 0x8000

const EVFILT_READ = -0x1

const EVFILT_WRITE = -0x2

const EVFILT_USER = -0xb

const NOTE_TRIGGER = 0x1000000

struct Rtprio {
    type: uint16,
    prio: uint16,
}

struct Thrparam {
    start_func: uintptr,
    arg: unsafe::Pointer,
    stack_base: uintptr,
    stack_size: uintptr,
    tls_base: unsafe::Pointer,
    tls_size: uintptr,
    child_tid: unsafe::Pointer,
    parent_tid: &int64,
    flags: int32,
    pad_cgo_0: [byte; 4],
    rtp: &Rtprio,
    spare: [uintptr; 3],
}

type Thread = int64

struct Sigset {
    bits: [uint32; 4],
}

struct Stackt {
    ss_sp: uintptr,
    ss_size: uintptr,
    ss_flags: int32,
    pad_cgo_0: [byte; 4],
}

struct Siginfo_inner {
    si_signo: int32,
    si_errno: int32,
    si_code: int32,
    si_pid: int32,
    si_uid: uint32,
    si_status: int32,
    si_addr: uint64,
    si_value: [byte; 8],
    reason: [byte; 40],
}

struct Gpregs {
    gp_ra: uint64,
    gp_sp: uint64,
    gp_gp: uint64,
    gp_tp: uint64,
    gp_t: [uint64; 7],
    gp_s: [uint64; 12],
    gp_a: [uint64; 8],
    gp_sepc: uint64,
    gp_sstatus: uint64,
}

struct Fpregs {
    fp_x: [uint64; 64],
    fp_fcsr: uint64,
    fp_flags: int32,
    pad: int32,
}

struct Mcontext {
    mc_gpregs: Gpregs,
    mc_fpregs: Fpregs,
    mc_flags: int32,
    mc_pad: int32,
    mc_spare: [uint64; 8],
}

struct Ucontext {
    uc_sigmask: Sigset,
    uc_mcontext: Mcontext,
    uc_link: &Ucontext,
    uc_stack: Stackt,
    uc_flags: int32,
    spare: [int32; 4],
    pad_cgo_0: [byte; 12],
}

struct Timespec {
    tv_sec: int64,
    tv_nsec: int64,
}

//x:nosplit
function (mutable ts: &Timespec).set_nsec(ns: int64) {
    ts.tv_sec = ns / 1e9
    ts.tv_nsec = ns % 1e9
}

struct Timeval {
    tv_sec: int64,
    tv_usec: int64,
}

function (mutable tv: &Timeval).set_usec(x: int32) {
    tv.tv_usec = x as int64
}

struct Itimerval {
    it_interval: Timeval,
    it_value: Timeval,
}

struct Umtx_time {
    timeout: Timespec,
    flags: uint32,
    clockid: uint32,
}

struct Keventt {
    ident: uint64,
    filter: int16,
    flags: uint16,
    fflags: uint32,
    data: int64,
    udata: &byte,
    ext: [uint64; 4],
}

struct Bintime {
    sec: int64,
    frac: uint64,
}

struct VdsoTimehands {
    algo: uint32,
    gen: uint32,
    scale: uint64,
    offset_count: uint32,
    counter_mask: uint32,
    offset: Bintime,
    boottime: Bintime,
    physical: uint32,
    res: [uint32; 7],
}

struct VdsoTimekeep {
    ver: uint32,
    enabled: uint32,
    current: uint32,
    pad_cgo_0: [byte; 4],
}

const VDSO_TK_VER_CURR = 0x1

const VDSO_TIMEHANDS_SIZE = 0x58

const VDSO_TIMEKEEP_SIZE = 0x10
