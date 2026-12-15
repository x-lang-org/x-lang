// created by cgo -cdefs and then converted to Go
// cgo -cdefs defs_dragonfly.go

// X 0.0.2 — src/runtime/defs_dragonfly_amd64.x
module runtime

import unsafe

const EINTR = 0x4

const EFAULT = 0xe

const EBUSY = 0x10

const EAGAIN = 0x23

const ETIMEDOUT = 0x3c

const O_WRONLY_inner = 0x1

const O_NONBLOCK = 0x4

const O_CREAT_inner = 0x200

const O_TRUNC_inner = 0x400

const O_CLOEXEC = 0x20000

const PROT_NONE = 0x0

const PROT_READ = 0x1

const PROT_WRITE = 0x2

const PROT_EXEC = 0x4

const MAP_ANON_inner = 0x1000

const MAP_PRIVATE_inner = 0x2

const MAP_FIXED_inner = 0x10

const MADV_DONTNEED = 0x4

const MADV_FREE = 0x5

const SA_SIGINFO = 0x40

const SA_RESTART = 0x2

const SA_ONSTACK = 0x1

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

const EV_ERROR = 0x4000

const EV_EOF = 0x8000

const EVFILT_READ = -0x1

const EVFILT_WRITE = -0x2

const EVFILT_USER = -0x9

const NOTE_TRIGGER = 0x1000000

struct Rtprio {
    type: uint16,
    prio: uint16,
}

struct Lwpparams {
    start_func: uintptr,
    arg: unsafe::Pointer,
    stack: uintptr,
    tid1: unsafe::Pointer,
    tid2: unsafe::Pointer,
}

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
    si_band: int64,
    spare: [int32; 7],
    pad_cgo_0: [byte; 4],
}

struct Mcontext {
    mc_onstack: uint64,
    mc_rdi: uint64,
    mc_rsi: uint64,
    mc_rdx: uint64,
    mc_rcx: uint64,
    mc_r8: uint64,
    mc_r9: uint64,
    mc_rax: uint64,
    mc_rbx: uint64,
    mc_rbp: uint64,
    mc_r10: uint64,
    mc_r11: uint64,
    mc_r12: uint64,
    mc_r13: uint64,
    mc_r14: uint64,
    mc_r15: uint64,
    mc_xflags: uint64,
    mc_trapno: uint64,
    mc_addr: uint64,
    mc_flags: uint64,
    mc_err: uint64,
    mc_rip: uint64,
    mc_cs: uint64,
    mc_rflags: uint64,
    mc_rsp: uint64,
    mc_ss: uint64,
    mc_len: uint32,
    mc_fpformat: uint32,
    mc_ownedfp: uint32,
    mc_reserved: uint32,
    mc_unused: [uint32; 8],
    mc_fpregs: [int32; 256],
}

struct Ucontext {
    uc_sigmask: Sigset,
    pad_cgo_0: [byte; 48],
    uc_mcontext: Mcontext,
    uc_link: &Ucontext,
    uc_stack: Stackt,
    spare: [int32; 8],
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

struct Keventt {
    ident: uint64,
    filter: int16,
    flags: uint16,
    fflags: uint32,
    data: int64,
    udata: &byte,
}
