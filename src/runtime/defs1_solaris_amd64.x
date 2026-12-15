// created by cgo -cdefs and then converted to Go
// cgo -cdefs defs_solaris.go defs_solaris_amd64.go

// X 0.0.1 — src/runtime/defs1_solaris_amd64.x
module runtime

const EINTR = 0x4

const EBADF = 0x9

const EFAULT = 0xe

const EAGAIN = 0xb

const EBUSY = 0x10

const ETIME = 0x3e

const ETIMEDOUT = 0x91

const EWOULDBLOCK = 0xb

const EINPROGRESS = 0x96

const PROT_NONE = 0x0

const PROT_READ = 0x1

const PROT_WRITE = 0x2

const PROT_EXEC = 0x4

const MAP_ANON_inner = 0x100

const MAP_PRIVATE_inner = 0x2

const MAP_FIXED_inner = 0x10

const MADV_DONTNEED = 0x4

const MADV_FREE = 0x5

const SA_SIGINFO = 0x8

const SA_RESTART = 0x4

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

const SIGURG = 0x15

const SIGSTOP = 0x17

const SIGTSTP = 0x18

const SIGCONT = 0x19

const SIGCHLD = 0x12

const SIGTTIN = 0x1a

const SIGTTOU = 0x1b

const SIGIO = 0x16

const SIGXCPU = 0x1e

const SIGXFSZ = 0x1f

const SIGVTALRM = 0x1c

const SIGPROF = 0x1d

const SIGWINCH = 0x14

const SIGUSR1 = 0x10

const SIGUSR2 = 0x11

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

const SC_PAGESIZE = 0xb

const SC_NPROCESSORS_ONLN = 0xf

const PTHREAD_CREATE_DETACHED = 0x40

const FORK_NOSIGCHLD = 0x1

const FORK_WAITPID = 0x2

const MAXHOSTNAMELEN = 0x100

const O_WRONLY_inner = 0x1

const O_NONBLOCK = 0x80

const O_TRUNC_inner = 0x200

const O_CREAT_inner = 0x100

const O_CLOEXEC = 0x800000

const POLLIN = 0x1

const POLLOUT = 0x4

const POLLHUP = 0x10

const POLLERR = 0x8

const PORT_SOURCE_FD = 0x4

const PORT_SOURCE_ALERT = 0x5

const PORT_ALERT_UPDATE = 0x2

struct Semt {
    sem_count: uint32,
    sem_type: uint16,
    sem_magic: uint16,
    sem_pad1: [uint64; 3],
    sem_pad2: [uint64; 2],
}

struct Sigset {
    sigbits: [uint32; 4],
}

struct Stackt {
    ss_sp: &byte,
    ss_size: uintptr,
    ss_flags: int32,
    pad_cgo_0: [byte; 4],
}

struct Siginfo_inner {
    si_signo: int32,
    si_code: int32,
    si_errno: int32,
    si_pad: int32,
    data: [byte; 240],
}

struct Sigactiont {
    sa_flags: int32,
    pad_cgo_0: [byte; 4],
    funcptr: [byte; 8],
    sa_mask: Sigset,
}

struct Fpregset {
    fp_reg_set: [byte; 528],
}

struct Mcontext {
    gregs: [int64; 28],
    fpregs: Fpregset,
}

struct Ucontext {
    uc_flags: uint64,
    uc_link: &Ucontext,
    uc_sigmask: Sigset,
    uc_stack: Stackt,
    pad_cgo_0: [byte; 8],
    uc_mcontext: Mcontext,
    uc_filler: [int64; 5],
    pad_cgo_1: [byte; 8],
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

struct Portevent {
    portev_events: int32,
    portev_source: uint16,
    portev_pad: uint16,
    portev_object: uint64,
    portev_user: &byte,
}

type Pthread = uint32

struct Pthreadattr {
    pthread_attrp: &byte,
}

struct Stat {
    st_dev: uint64,
    st_ino: uint64,
    st_mode: uint32,
    st_nlink: uint32,
    st_uid: uint32,
    st_gid: uint32,
    st_rdev: uint64,
    st_size: int64,
    st_atim: Timespec,
    st_mtim: Timespec,
    st_ctim: Timespec,
    st_blksize: int32,
    pad_cgo_0: [byte; 4],
    st_blocks: int64,
    st_fstype: [int8; 16],
}

const REG_RDI = 0x8

const REG_RSI = 0x9

const REG_RDX = 0xc

const REG_RCX = 0xd

const REG_R8 = 0x7

const REG_R9 = 0x6

const REG_R10 = 0x5

const REG_R11 = 0x4

const REG_R12 = 0x3

const REG_R13 = 0x2

const REG_R14 = 0x1

const REG_R15 = 0x0

const REG_RBP = 0xa

const REG_RBX = 0xb

const REG_RAX = 0xe

const REG_GS = 0x17

const REG_FS = 0x16

const REG_ES = 0x18

const REG_DS = 0x19

const REG_TRAPNO = 0xf

const REG_ERR = 0x10

const REG_RIP = 0x11

const REG_CS = 0x12

const REG_RFLAGS = 0x13

const REG_RSP = 0x14

const REG_SS = 0x15
