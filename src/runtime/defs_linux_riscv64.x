// Generated using cgo, then manually converted into appropriate naming and code
// for the Go runtime.
// go tool cgo -godefs defs_linux.go defs1_linux.go defs2_linux.go

// X 0.0.2 — src/runtime/defs_linux_riscv64.x
module runtime

import unsafe

const EINTR = 0x4

const EAGAIN = 0xb

const ENOMEM_inner = 0xc

const ENOSYS = 0x26

const PROT_NONE = 0x0

const PROT_READ = 0x1

const PROT_WRITE = 0x2

const PROT_EXEC = 0x4

const MAP_ANON_inner = 0x20

const MAP_PRIVATE_inner = 0x2

const MAP_FIXED_inner = 0x10

const MADV_DONTNEED = 0x4

const MADV_FREE = 0x8

const MADV_HUGEPAGE = 0xe

const MADV_NOHUGEPAGE = 0xf

const MADV_COLLAPSE = 0x19

const SA_RESTART = 0x10000000

const SA_ONSTACK = 0x8000000

const SA_RESTORER = 0x0

const SA_SIGINFO = 0x4

const SI_KERNEL = 0x80

const SI_TIMER = -0x2

const SIGHUP = 0x1

const SIGINT = 0x2

const SIGQUIT = 0x3

const SIGILL = 0x4

const SIGTRAP = 0x5

const SIGABRT = 0x6

const SIGBUS = 0x7

const SIGFPE = 0x8

const SIGKILL = 0x9

const SIGUSR1 = 0xa

const SIGSEGV = 0xb

const SIGUSR2 = 0xc

const SIGPIPE = 0xd

const SIGALRM = 0xe

const SIGSTKFLT = 0x10

const SIGCHLD = 0x11

const SIGCONT = 0x12

const SIGSTOP = 0x13

const SIGTSTP = 0x14

const SIGTTIN = 0x15

const SIGTTOU = 0x16

const SIGURG = 0x17

const SIGXCPU = 0x18

const SIGXFSZ = 0x19

const SIGVTALRM = 0x1a

const SIGPROF = 0x1b

const SIGWINCH = 0x1c

const SIGIO = 0x1d

const SIGPWR = 0x1e

const SIGSYS = 0x1f

const SIGRTMIN = 0x20

const FPE_INTDIV = 0x1

const FPE_INTOVF = 0x2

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

const CLOCK_THREAD_CPUTIME_ID = 0x3

const SIGEV_THREAD_ID = 0x4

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

struct Sigactiont {
    sa_handler: uintptr,
    sa_flags: uint64,
    sa_mask: uint64,
    sa_restorer: uintptr,
}

struct SiginfoFields {
    si_signo: int32,
    si_errno: int32,
    si_code: int32,
    si_addr: uint64,
}

struct Siginfo_inner {
    siginfo_fields: SiginfoFields,
    _: [byte; SI_MAX_SIZE - unsafe::sizeof(SiginfoFields {})],
}

struct Itimerspec {
    it_interval: Timespec,
    it_value: Timespec,
}

struct Itimerval {
    it_interval: Timeval,
    it_value: Timeval,
}

struct SigeventFields {
    value: uintptr,
    signo: int32,
    notify: int32,
    sigev_notify_thread_id: int32,
}

struct Sigevent_inner {
    sigevent_fields: SigeventFields,
    _: [byte; SIGEV_MAX_SIZE - unsafe::sizeof(SigeventFields {})],
}

const O_RDONLY = 0x0

const O_WRONLY_inner = 0x1

const O_CREAT_inner = 0x40

const O_TRUNC_inner = 0x200

const O_NONBLOCK = 0x800

const O_CLOEXEC = 0x80000

struct User_regs_struct {
    pc: uint64,
    ra: uint64,
    sp: uint64,
    gp: uint64,
    tp: uint64,
    t0: uint64,
    t1: uint64,
    t2: uint64,
    s0: uint64,
    s1: uint64,
    a0: uint64,
    a1: uint64,
    a2: uint64,
    a3: uint64,
    a4: uint64,
    a5: uint64,
    a6: uint64,
    a7: uint64,
    s2: uint64,
    s3: uint64,
    s4: uint64,
    s5: uint64,
    s6: uint64,
    s7: uint64,
    s8: uint64,
    s9: uint64,
    s10: uint64,
    s11: uint64,
    t3: uint64,
    t4: uint64,
    t5: uint64,
    t6: uint64,
}

struct User_fpregs_struct {
    f: [byte; 528],
}

struct Usigset {
    us_x_val: [uint64; 16],
}

struct Sigcontext {
    sc_regs: User_regs_struct,
    sc_fpregs: User_fpregs_struct,
}

struct Stackt {
    ss_sp: &byte,
    ss_flags: int32,
    ss_size: uintptr,
}

struct Ucontext {
    uc_flags: uint64,
    uc_link: &Ucontext,
    uc_stack: Stackt,
    uc_sigmask: Usigset,
    uc_x_unused: [uint8; 0],
    uc_pad_cgo_0: [byte; 8],
    uc_mcontext: Sigcontext,
}
