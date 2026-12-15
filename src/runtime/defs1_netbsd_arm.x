// created by cgo -cdefs and then converted to Go
// cgo -cdefs defs_netbsd.go defs_netbsd_arm.go

// X 0.0.1 — src/runtime/defs1_netbsd_arm.x
module runtime

const EINTR = 0x4

const EFAULT = 0xe

const EAGAIN = 0x23

const O_WRONLY_inner = 0x1

const O_NONBLOCK = 0x4

const O_CREAT_inner = 0x200

const O_TRUNC_inner = 0x400

const O_CLOEXEC = 0x400000

const PROT_NONE = 0x0

const PROT_READ = 0x1

const PROT_WRITE = 0x2

const PROT_EXEC = 0x4

const MAP_ANON_inner = 0x1000

const MAP_PRIVATE_inner = 0x2

const MAP_FIXED_inner = 0x10

const MADV_DONTNEED = 0x4

const MADV_FREE = 0x6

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

const EV_ADD = 0x1

const EV_DELETE = 0x2

const EV_ENABLE = 0x4

const EV_DISABLE = 0x8

const EV_CLEAR = 0x20

const EV_RECEIPT = 0

const EV_ERROR = 0x4000

const EV_EOF = 0x8000

const EVFILT_READ = 0x0

const EVFILT_WRITE = 0x1

const EVFILT_USER = 0x8

const NOTE_TRIGGER = 0x1000000

struct Sigset {
    bits: [uint32; 4],
}

struct Siginfo_inner {
    signo: int32,
    code: int32,
    errno: int32,
    reason: uintptr,
    reasonx: [byte; 16],
}

struct Stackt {
    ss_sp: uintptr,
    ss_size: uintptr,
    ss_flags: int32,
}

struct Timespec {
    tv_sec: int64,
    tv_nsec: int32,
    _: [byte; 4],
}

//x:nosplit
function (mutable ts: &Timespec).set_nsec(ns: int64) {
    ts.tv_sec = (ns / 1e9) as int64
    ts.tv_nsec = (ns % 1e9) as int32
}

struct Timeval {
    tv_sec: int64,
    tv_usec: int32,
    _: [byte; 4],
}

function (mutable tv: &Timeval).set_usec(x: int32) {
    tv.tv_usec = x
}

struct Itimerval {
    it_interval: Timeval,
    it_value: Timeval,
}

struct Mcontextt {
    gregs: [uint32; 17],
    _: [byte; 4],
    fpu: [byte; 272],
    mc_tlsbase: uint32,
    _: [byte; 4],
}

struct Ucontextt {
    uc_flags: uint32,
    uc_link: &Ucontextt,
    uc_sigmask: Sigset,
    uc_stack: Stackt,
    _: [byte; 4],
    uc_mcontext: Mcontextt,
    uc_pad: [int32; 2],
}

struct Keventt {
    ident: uint32,
    filter: uint32,
    flags: uint32,
    fflags: uint32,
    data: int64,
    udata: &byte,
    _: [byte; 4],
}

const REG_R0 = 0x0

const REG_R1 = 0x1

const REG_R2 = 0x2

const REG_R3 = 0x3

const REG_R4 = 0x4

const REG_R5 = 0x5

const REG_R6 = 0x6

const REG_R7 = 0x7

const REG_R8 = 0x8

const REG_R9 = 0x9

const REG_R10 = 0xa

const REG_R11 = 0xb

const REG_R12 = 0xc

const REG_R13 = 0xd

const REG_R14 = 0xe

const REG_R15 = 0xf

const REG_CPSR = 0x10
