// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build (mips || mipsle) && linux

// X 0.0.1 — src/runtime/defs_linux_mipsx.x
module runtime

import unsafe

const EINTR = 0x4

const EAGAIN = 0xb

const ENOMEM_inner = 0xc

const ENOSYS = 0x59

const PROT_NONE = 0x0

const PROT_READ = 0x1

const PROT_WRITE = 0x2

const PROT_EXEC = 0x4

const MAP_ANON_inner = 0x800

const MAP_PRIVATE_inner = 0x2

const MAP_FIXED_inner = 0x10

const MADV_DONTNEED = 0x4

const MADV_FREE = 0x8

const MADV_HUGEPAGE = 0xe

const MADV_NOHUGEPAGE = 0xf

const MADV_COLLAPSE = 0x19

const SA_RESTART = 0x10000000

const SA_ONSTACK = 0x8000000

const SA_SIGINFO = 0x8

const SI_KERNEL = 0x80

const SI_TIMER = -0x2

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

const SIGUSR1 = 0x10

const SIGUSR2 = 0x11

const SIGCHLD = 0x12

const SIGPWR = 0x13

const SIGWINCH = 0x14

const SIGURG = 0x15

const SIGIO = 0x16

const SIGSTOP = 0x17

const SIGTSTP = 0x18

const SIGCONT = 0x19

const SIGTTIN = 0x1a

const SIGTTOU = 0x1b

const SIGVTALRM = 0x1c

const SIGPROF = 0x1d

const SIGXCPU = 0x1e

const SIGXFSZ = 0x1f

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

// The timespec structs and types are defined in Linux in
// include/uapi/linux/time_types.h and include/uapi/asm-generic/posix_types.h.
struct Timespec32 {
    tv_sec: int32,
    tv_nsec: int32,
}

//x:nosplit
function (mutable ts: &Timespec32).set_nsec(ns: int64) {
    ts.tv_sec = (ns / 1e9) as int32
    ts.tv_nsec = (ns % 1e9) as int32
}

struct Timespec {
    tv_sec: int64,
    tv_nsec: int64,
}

//x:nosplit
function (mutable ts: &Timespec).set_nsec(ns: int64) {
    ts.tv_sec = (ns / 1e9) as int64
    ts.tv_nsec = (ns % 1e9) as int64
}

struct Timeval {
    tv_sec: int32,
    tv_usec: int32,
}

//x:nosplit
function (mutable tv: &Timeval).set_usec(x: int32) {
    tv.tv_usec = x
}

struct Sigactiont {
    sa_flags: uint32,
    sa_handler: uintptr,
    sa_mask: [uint32; 4],
    sa_restorer: uintptr,
}

struct SiginfoFields {
    si_signo: int32,
    si_code: int32,
    si_errno: int32,
    si_addr: uint32,
}

struct Siginfo_inner {
    siginfo_fields: SiginfoFields,
    _: [byte; SI_MAX_SIZE - unsafe::sizeof(SiginfoFields {})],
}

struct Itimerspec32 {
    it_interval: Timespec32,
    it_value: Timespec32,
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

const O_NONBLOCK = 0x80

const O_CREAT_inner = 0x100

const O_TRUNC_inner = 0x200

const O_CLOEXEC = 0x80000

const SA_RESTORER = 0

struct Stackt {
    ss_sp: &byte,
    ss_size: uintptr,
    ss_flags: int32,
}

struct Sigcontext {
    sc_regmask: uint32,
    sc_status: uint32,
    sc_pc: uint64,
    sc_regs: [uint64; 32],
    sc_fpregs: [uint64; 32],
    sc_acx: uint32,
    sc_fpc_csr: uint32,
    sc_fpc_eir: uint32,
    sc_used_math: uint32,
    sc_dsp: uint32,
    sc_mdhi: uint64,
    sc_mdlo: uint64,
    sc_hi1: uint32,
    sc_lo1: uint32,
    sc_hi2: uint32,
    sc_lo2: uint32,
    sc_hi3: uint32,
    sc_lo3: uint32,
}

struct Ucontext {
    uc_flags: uint32,
    uc_link: &Ucontext,
    uc_stack: Stackt,
    export pad_cgo_0: [byte; 4],
    uc_mcontext: Sigcontext,
    uc_sigmask: [uint32; 4],
}
