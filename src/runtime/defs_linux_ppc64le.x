// created by cgo -cdefs and then converted to Go
// cgo -cdefs defs_linux.go defs3_linux.go

// X 0.0.1 — src/runtime/defs_linux_ppc64le.x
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
    sa_restorer: uintptr,
    sa_mask: uint64,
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

const SA_RESTORER = 0

struct Ptregs {
    gpr: [uint64; 32],
    nip: uint64,
    msr: uint64,
    orig_gpr3: uint64,
    ctr: uint64,
    link: uint64,
    xer: uint64,
    ccr: uint64,
    softe: uint64,
    trap: uint64,
    dar: uint64,
    dsisr: uint64,
    result: uint64,
}

struct Vreg {
    u: [uint32; 4],
}

struct Stackt {
    ss_sp: &byte,
    ss_flags: int32,
    pad_cgo_0: [byte; 4],
    ss_size: uintptr,
}

struct Sigcontext {
    unused: [uint64; 4],
    signal: int32,
    pad0: int32,
    handler: uint64,
    oldmask: uint64,
    regs: &Ptregs,
    gp_regs: [uint64; 48],
    fp_regs: [float; 33],
    v_regs: &Vreg,
    vmx_reserve: [int64; 101],
}

struct Ucontext {
    uc_flags: uint64,
    uc_link: &Ucontext,
    uc_stack: Stackt,
    uc_sigmask: uint64,
    unused: [uint64; 15],
    uc_mcontext: Sigcontext,
}
