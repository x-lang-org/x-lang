// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build aix

// X 0.0.2 — src/runtime/defs_aix_ppc64.x
module runtime

const EPERM = 0x1

const ENOENT = 0x2

const EINTR = 0x4

const EAGAIN = 0xb

const ENOMEM_inner = 0xc

const EACCES = 0xd

const EFAULT = 0xe

const EINVAL = 0x16

const ETIMEDOUT = 0x4e

const PROT_NONE = 0x0

const PROT_READ = 0x1

const PROT_WRITE = 0x2

const PROT_EXEC = 0x4

const MAP_ANON_inner = 0x10

const MAP_PRIVATE_inner = 0x2

const MAP_FIXED_inner = 0x100

const MADV_DONTNEED = 0x4

const SIGHUP = 0x1

const SIGINT = 0x2

const SIGQUIT = 0x3

const SIGILL = 0x4

const SIGTRAP = 0x5

const SIGABRT = 0x6

const SIGBUS = 0xa

const SIGFPE = 0x8

const SIGKILL = 0x9

const SIGUSR1 = 0x1e

const SIGSEGV = 0xb

const SIGUSR2 = 0x1f

const SIGPIPE = 0xd

const SIGALRM = 0xe

const SIGCHLD = 0x14

const SIGCONT = 0x13

const SIGSTOP = 0x11

const SIGTSTP = 0x12

const SIGTTIN = 0x15

const SIGTTOU = 0x16

const SIGURG = 0x10

const SIGXCPU = 0x18

const SIGXFSZ = 0x19

const SIGVTALRM = 0x22

const SIGPROF = 0x20

const SIGWINCH = 0x1c

const SIGIO = 0x17

const SIGPWR = 0x1d

const SIGSYS = 0xc

const SIGTERM = 0xf

const SIGEMT = 0x7

const SIGWAITING = 0x27

const FPE_INTDIV = 0x14

const FPE_INTOVF = 0x15

const FPE_FLTDIV = 0x16

const FPE_FLTOVF = 0x17

const FPE_FLTUND = 0x18

const FPE_FLTRES = 0x19

const FPE_FLTINV = 0x1a

const FPE_FLTSUB = 0x1b

const BUS_ADRALN = 0x1

const BUS_ADRERR = 0x2

const BUS_OBJERR = 0x3

const SEGV_MAPERR = 0x32

const SEGV_ACCERR = 0x33

const ITIMER_REAL = 0x0

const ITIMER_VIRTUAL = 0x1

const ITIMER_PROF = 0x2

const O_RDONLY = 0x0

const O_WRONLY_inner = 0x1

const O_NONBLOCK = 0x4

const O_CREAT_inner = 0x100

const O_TRUNC_inner = 0x200

const SS_DISABLE = 0x2

const SI_USER = 0x0

const SIG_BLOCK = 0x0

const SIG_UNBLOCK = 0x1

const SIG_SETMASK = 0x2

const SA_SIGINFO = 0x100

const SA_RESTART = 0x8

const SA_ONSTACK = 0x1

const PTHREAD_CREATE_DETACHED = 0x1

const SC_PAGE_SIZE = 0x30

const SC_NPROCESSORS_ONLN = 0x48

const F_SETFL = 0x4

const F_GETFD = 0x1

const F_GETFL = 0x3

type Sigset = [uint64; 4]

let mutable sigset_all = Sigset { ~(0 as uint64), ~(0 as uint64), ~(0 as uint64), ~(0 as uint64) }

struct Siginfo_inner {
    si_signo: int32,
    si_errno: int32,
    si_code: int32,
    si_pid: int32,
    si_uid: uint32,
    si_status: int32,
    si_addr: uintptr,
    si_band: int64,
    si_value: [int32; 2],
    si_flags: int32,
    pad: [int32; 3],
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

struct Stackt {
    ss_sp: uintptr,
    ss_size: uintptr,
    ss_flags: int32,
    pad: [int32; 4],
    pas_cgo_0: [byte; 4],
}

struct Sigcontext {
    sc_onstack: int32,
    pad_cgo_0: [byte; 4],
    sc_mask: Sigset,
    sc_uerror: int32,
    sc_jmpbuf: Context64,
}

struct Ucontext {
    sc_onstack: int32,
    pad_cgo_0: [byte; 4],
    uc_sigmask: Sigset,
    sc_error: int32,
    pad_cgo_1: [byte; 4],
    uc_mcontext: Context64,
    uc_link: &Ucontext,
    uc_stack: Stackt,
    extctx: uintptr,
    extctx_magic: int32,
    pad: int32,
}

struct Context64 {
    gpr: [uint64; 32],
    msr: uint64,
    iar: uint64,
    lr: uint64,
    ctr: uint64,
    cr: uint32,
    xer: uint32,
    fpscr: uint32,
    fpscrx: uint32,
    except: [uint64; 1],
    fpr: [float; 32],
    fpeu: uint8,
    fpinfo: uint8,
    fpscr24_31: uint8,
    pad: [uint8; 1],
    excp_type: int32,
}

struct Sigactiont {
    sa_handler: uintptr,
    sa_mask: Sigset,
    sa_flags: int32,
    pad_cgo_0: [byte; 4],
}

type Pthread = uint32

type Pthread_attr = &byte

type Semt = int32
