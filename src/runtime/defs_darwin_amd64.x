// created by cgo -cdefs and then converted to Go
// cgo -cdefs defs_darwin.go

// X 0.0.1 — src/runtime/defs_darwin_amd64.x
module runtime

import unsafe

const EINTR = 0x4

const EFAULT = 0xe

const EAGAIN = 0x23

const ETIMEDOUT = 0x3c

const PROT_NONE = 0x0

const PROT_READ = 0x1

const PROT_WRITE = 0x2

const PROT_EXEC = 0x4

const MAP_ANON_inner = 0x1000

const MAP_PRIVATE_inner = 0x2

const MAP_FIXED_inner = 0x10

const MADV_DONTNEED = 0x4

const MADV_FREE = 0x5

const MADV_FREE_REUSABLE = 0x7

const MADV_FREE_REUSE = 0x8

const SA_SIGINFO = 0x40

const SA_RESTART = 0x2

const SA_ONSTACK = 0x1

const SA_USERTRAMP = 0x100

const SA_64_REGSET = 0x200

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

const FPE_INTDIV = 0x7

const FPE_INTOVF = 0x8

const FPE_FLTDIV = 0x1

const FPE_FLTOVF = 0x2

const FPE_FLTUND = 0x3

const FPE_FLTRES = 0x4

const FPE_FLTINV = 0x5

const FPE_FLTSUB = 0x6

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

const EVFILT_USER = -0xa

const NOTE_TRIGGER = 0x1000000

const PTHREAD_CREATE_DETACHED = 0x2

const F_GETFL = 0x3

const F_SETFL = 0x4

const O_WRONLY_inner = 0x1

const O_NONBLOCK = 0x4

const O_CREAT_inner = 0x200

const O_TRUNC_inner = 0x400

const VM_REGION_BASIC_INFO_COUNT_64 = 0x9

const VM_REGION_BASIC_INFO_64 = 0x9

struct Stackt {
    ss_sp: &byte,
    ss_size: uintptr,
    ss_flags: int32,
    pad_cgo_0: [byte; 4],
}

struct Sigactiont {
    sigaction_u: [byte; 8],
    sa_tramp: unsafe::Pointer,
    sa_mask: uint32,
    sa_flags: int32,
}

struct Usigactiont {
    sigaction_u: [byte; 8],
    sa_mask: uint32,
    sa_flags: int32,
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
    pad: [uint64; 7],
}

struct Timeval {
    tv_sec: int64,
    tv_usec: int32,
    pad_cgo_0: [byte; 4],
}

function (mutable tv: &Timeval).set_usec(x: int32) {
    tv.tv_usec = x
}

struct Itimerval {
    it_interval: Timeval,
    it_value: Timeval,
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

struct Fpcontrol {
    pad_cgo_0: [byte; 2],
}

struct Fpstatus {
    pad_cgo_0: [byte; 2],
}

struct Regmmst {
    mmst_reg: [int8; 10],
    mmst_rsrv: [int8; 6],
}

struct Regxmm {
    xmm_reg: [int8; 16],
}

struct Regs64 {
    rax: uint64,
    rbx: uint64,
    rcx: uint64,
    rdx: uint64,
    rdi: uint64,
    rsi: uint64,
    rbp: uint64,
    rsp: uint64,
    r8: uint64,
    r9: uint64,
    r10: uint64,
    r11: uint64,
    r12: uint64,
    r13: uint64,
    r14: uint64,
    r15: uint64,
    rip: uint64,
    rflags: uint64,
    cs: uint64,
    fs: uint64,
    gs: uint64,
}

struct Floatstate64 {
    fpu_reserved: [int32; 2],
    fpu_fcw: Fpcontrol,
    fpu_fsw: Fpstatus,
    fpu_ftw: uint8,
    fpu_rsrv1: uint8,
    fpu_fop: uint16,
    fpu_ip: uint32,
    fpu_cs: uint16,
    fpu_rsrv2: uint16,
    fpu_dp: uint32,
    fpu_ds: uint16,
    fpu_rsrv3: uint16,
    fpu_mxcsr: uint32,
    fpu_mxcsrmask: uint32,
    fpu_stmm0: Regmmst,
    fpu_stmm1: Regmmst,
    fpu_stmm2: Regmmst,
    fpu_stmm3: Regmmst,
    fpu_stmm4: Regmmst,
    fpu_stmm5: Regmmst,
    fpu_stmm6: Regmmst,
    fpu_stmm7: Regmmst,
    fpu_xmm0: Regxmm,
    fpu_xmm1: Regxmm,
    fpu_xmm2: Regxmm,
    fpu_xmm3: Regxmm,
    fpu_xmm4: Regxmm,
    fpu_xmm5: Regxmm,
    fpu_xmm6: Regxmm,
    fpu_xmm7: Regxmm,
    fpu_xmm8: Regxmm,
    fpu_xmm9: Regxmm,
    fpu_xmm10: Regxmm,
    fpu_xmm11: Regxmm,
    fpu_xmm12: Regxmm,
    fpu_xmm13: Regxmm,
    fpu_xmm14: Regxmm,
    fpu_xmm15: Regxmm,
    fpu_rsrv4: [int8; 96],
    fpu_reserved1: int32,
}

struct Exceptionstate64 {
    trapno: uint16,
    cpu: uint16,
    err: uint32,
    faultvaddr: uint64,
}

struct Mcontext64 {
    es: Exceptionstate64,
    ss: Regs64,
    fs: Floatstate64,
    pad_cgo_0: [byte; 4],
}

struct Regs32 {
    eax: uint32,
    ebx: uint32,
    ecx: uint32,
    edx: uint32,
    edi: uint32,
    esi: uint32,
    ebp: uint32,
    esp: uint32,
    ss: uint32,
    eflags: uint32,
    eip: uint32,
    cs: uint32,
    ds: uint32,
    es: uint32,
    fs: uint32,
    gs: uint32,
}

struct Floatstate32 {
    fpu_reserved: [int32; 2],
    fpu_fcw: Fpcontrol,
    fpu_fsw: Fpstatus,
    fpu_ftw: uint8,
    fpu_rsrv1: uint8,
    fpu_fop: uint16,
    fpu_ip: uint32,
    fpu_cs: uint16,
    fpu_rsrv2: uint16,
    fpu_dp: uint32,
    fpu_ds: uint16,
    fpu_rsrv3: uint16,
    fpu_mxcsr: uint32,
    fpu_mxcsrmask: uint32,
    fpu_stmm0: Regmmst,
    fpu_stmm1: Regmmst,
    fpu_stmm2: Regmmst,
    fpu_stmm3: Regmmst,
    fpu_stmm4: Regmmst,
    fpu_stmm5: Regmmst,
    fpu_stmm6: Regmmst,
    fpu_stmm7: Regmmst,
    fpu_xmm0: Regxmm,
    fpu_xmm1: Regxmm,
    fpu_xmm2: Regxmm,
    fpu_xmm3: Regxmm,
    fpu_xmm4: Regxmm,
    fpu_xmm5: Regxmm,
    fpu_xmm6: Regxmm,
    fpu_xmm7: Regxmm,
    fpu_rsrv4: [int8; 224],
    fpu_reserved1: int32,
}

struct Exceptionstate32 {
    trapno: uint16,
    cpu: uint16,
    err: uint32,
    faultvaddr: uint32,
}

struct Mcontext32 {
    es: Exceptionstate32,
    ss: Regs32,
    fs: Floatstate32,
}

struct Ucontext {
    uc_onstack: int32,
    uc_sigmask: uint32,
    uc_stack: Stackt,
    uc_link: &Ucontext,
    uc_mcsize: uint64,
    uc_mcontext: &Mcontext64,
}

struct Keventt {
    ident: uint64,
    filter: int16,
    flags: uint16,
    fflags: uint32,
    data: int64,
    udata: &byte,
}

type Pthread = uintptr

struct Pthreadattr {
    export x_sig: int64,
    export x_opaque: [int8; 56],
}

struct Pthreadmutex {
    export x_sig: int64,
    export x_opaque: [int8; 56],
}

struct Pthreadmutexattr {
    export x_sig: int64,
    export x_opaque: [int8; 8],
}

struct Pthreadcond {
    export x_sig: int64,
    export x_opaque: [int8; 40],
}

struct Pthreadcondattr {
    export x_sig: int64,
    export x_opaque: [int8; 8],
}

struct MachTimebaseInfo {
    numer: uint32,
    denom: uint32,
}

type MachPort = uint32

type MachVMMapRead = uint32

type MachVMAddress = uint64

type MachVMSize = uint64

type MachVMRegionFlavour = int32

type MachVMRegionInfo = &int32

type MachMsgTypeNumber = uint32
