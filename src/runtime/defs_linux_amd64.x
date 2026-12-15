// created by cgo -cdefs and then converted to Go
// cgo -cdefs defs_linux.go defs1_linux.go

// X 0.0.2 — src/runtime/defs_linux_amd64.x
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

const SA_RESTORER = 0x4000000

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

const AF_UNIX = 0x1

const SOCK_DGRAM = 0x2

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

struct Usigset {
    val: [uint64; 16],
}

struct Fpxreg {
    significand: [uint16; 4],
    exponent: uint16,
    padding: [uint16; 3],
}

struct Xmmreg {
    element: [uint32; 4],
}

struct Fpstate {
    cwd: uint16,
    swd: uint16,
    ftw: uint16,
    fop: uint16,
    rip: uint64,
    rdp: uint64,
    mxcsr: uint32,
    mxcr_mask: uint32,
    st: [Fpxreg; 8],
    xmm: [Xmmreg; 16],
    padding: [uint32; 24],
}

struct Fpxreg1 {
    significand: [uint16; 4],
    exponent: uint16,
    padding: [uint16; 3],
}

struct Xmmreg1 {
    element: [uint32; 4],
}

struct Fpstate1 {
    cwd: uint16,
    swd: uint16,
    ftw: uint16,
    fop: uint16,
    rip: uint64,
    rdp: uint64,
    mxcsr: uint32,
    mxcr_mask: uint32,
    st: [Fpxreg1; 8],
    xmm: [Xmmreg1; 16],
    padding: [uint32; 24],
}

struct Fpreg1 {
    significand: [uint16; 4],
    exponent: uint16,
}

struct Stackt {
    ss_sp: &byte,
    ss_flags: int32,
    pad_cgo_0: [byte; 4],
    ss_size: uintptr,
}

struct Mcontext {
    gregs: [uint64; 23],
    fpregs: &Fpstate,
    reserved1: [uint64; 8],
}

struct Ucontext {
    uc_flags: uint64,
    uc_link: &Ucontext,
    uc_stack: Stackt,
    uc_mcontext: Mcontext,
    uc_sigmask: Usigset,
    fpregs_mem: Fpstate,
}

struct Sigcontext {
    r8: uint64,
    r9: uint64,
    r10: uint64,
    r11: uint64,
    r12: uint64,
    r13: uint64,
    r14: uint64,
    r15: uint64,
    rdi: uint64,
    rsi: uint64,
    rbp: uint64,
    rbx: uint64,
    rdx: uint64,
    rax: uint64,
    rcx: uint64,
    rsp: uint64,
    rip: uint64,
    eflags: uint64,
    cs: uint16,
    gs: uint16,
    fs: uint16,
    pad0: uint16,
    err: uint64,
    trapno: uint64,
    oldmask: uint64,
    cr2: uint64,
    fpstate: &Fpstate1,
    reserved1: [uint64; 8],
}

struct Sockaddr_un {
    family: uint16,
    path: [byte; 108],
}
