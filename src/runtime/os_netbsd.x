// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/runtime/os_netbsd.x
module runtime

import internal.abi
import internal.goarch
import internal.runtime.atomic
import unsafe

const SS_DISABLE = 4

const SIG_BLOCK = 1

const SIG_UNBLOCK = 2

const SIG_SETMASK = 3

const NSIG = 33

const SI_USER = 0

// From NetBSD's <sys/ucontext.h>
const UC_SIGMASK = 0x01

const UC_CPU = 0x04

// From <sys/lwp.h>
const LWP_DETACHED = 0x00000040

struct MOS {
    waitsemacount: uint32,
}

//x:noescape
extern function setitimer(mode: int32, new: &Itimerval, old: &Itimerval)

//x:noescape
extern function sigaction(sig: uint32, new: &Sigactiont, old: &Sigactiont)

//x:noescape
extern function sigaltstack(new: &Stackt, old: &Stackt)

//x:noescape
extern function sigprocmask(how: int32, new: &Sigset, old: &Sigset)

//x:noescape
extern function sysctl(mib: &uint32, miblen: uint32, out: &byte, size: &uintptr, dst: &byte, ndst: uintptr) -> int32

extern function lwp_tramp()

extern function raiseproc(sig: uint32)

extern function lwp_kill(tid: int32, sig: integer)

//x:noescape
extern function getcontext(ctxt: unsafe::Pointer)

//x:noescape
extern function lwp_create(ctxt: unsafe::Pointer, flags: uintptr, lwpid: unsafe::Pointer) -> int32

//x:noescape
extern function lwp_park(clockid: int32, flags: int32, ts: &Timespec, unpark: int32, hint: unsafe::Pointer, unparkhint: unsafe::Pointer) -> int32

//x:noescape
extern function lwp_unpark(lwp: int32, hint: unsafe::Pointer) -> int32

extern function lwp_self() -> int32

extern function osyield()

//x:nosplit
function osyield_no_g() {
    osyield()
}

extern function kqueue() -> int32

//x:noescape
extern function kevent(kq: int32, ch: &Keventt, nch: int32, ev: &Keventt, nev: int32, ts: &Timespec) -> int32

extern function pipe2(flags: int32) -> (int32, int32, int32)

extern function fcntl_inner(fd: int32, cmd: int32, arg: int32) -> (int32, int32)

extern function issetugid() -> int32

const ESRCH = 3

const ETIMEDOUT = 60

// From NetBSD's <sys/time.h>
const CLOCK_REALTIME = 0

const CLOCK_VIRTUAL = 1

const CLOCK_PROF = 2

const CLOCK_MONOTONIC = 3

const TIMER_RELTIME = 0

const TIMER_ABSTIME = 1

let mutable sigset_all = Sigset { bits: ([uint32; 4]) { ~(0 as uint32), ~(0 as uint32), ~(0 as uint32), ~(0 as uint32) } }

const CTL_HW = 6

const HW_NCPU = 3

const HW_PAGESIZE = 7

const HW_NCPUONLINE = 16

//x:linkname sysctl_int runtime.sysctlInt
function sysctl_int(mutable mib: [uint32]) -> (int32, boolean) {
    let mutable out: int32 = 0
    let mutable nout = unsafe::sizeof(out)
    let ret = sysctl(&mib[0], mib.length() as uint32, (&out) as unsafe::Pointer as &byte, &nout, nil, 0)
    if ret < 0 {
        return (0, false)
    }
    return (out, true)
}

//x:linkname get_cpu_count runtime.getCPUCount
function get_cpu_count() -> int32 {
    {
        let (n, ok) = sysctl_int([CTL_HW, HW_NCPUONLINE])
        if ok {
            return n as int32
        }
    }
    {
        let (n, ok) = sysctl_int([CTL_HW, HW_NCPU])
        if ok {
            return n as int32
        }
    }
    return 1
}

//x:linkname get_page_size runtime.getPageSize
function get_page_size() -> uintptr {
    let mutable mib = ([uint32; 2]) { CTL_HW, HW_PAGESIZE }
    let mutable out = 0 as uint32
    let mutable nout = unsafe::sizeof(out)
    let ret = sysctl(&mib[0], 2, (&out) as unsafe::Pointer as &byte, &nout, nil, 0)
    if ret >= 0 {
        return out as uintptr
    }
    return 0
}

//x:nosplit
function semacreate(mp: &M_inner) {
}

//x:nosplit
function semasleep(ns: int64) -> int32 {
    let mutable gp = getg_inner()
    let mutable deadline: int64 = 0
    if ns >= 0 {
        deadline = nanotime_inner() + ns
    }
    loop {
        let v = atomic::load(&gp.m.m_os.waitsemacount)
        if v > 0 {
            if atomic::cas(&gp.m.m_os.waitsemacount, v, v - 1) {
                return 0
            }
            continue
        }
        let mutable tsp: &Timespec = nil
        let mutable ts = Timespec {}
        if ns >= 0 {
            let wait = deadline - nanotime_inner()
            if wait <= 0 {
                return -1
            }
            ts.set_nsec(wait)
            tsp = &ts
        }
        let ret = lwp_park(CLOCK_MONOTONIC, TIMER_RELTIME, tsp, 0, (&gp.m.m_os.waitsemacount) as unsafe::Pointer, nil)
        if ret == ETIMEDOUT {
            return -1
        }
    }
}

//x:nosplit
function semawakeup(mutable mp: &M_inner) {
    atomic::xadd(&mp.m_os.waitsemacount, 1)
    let ret = lwp_unpark(mp.procid as int32, (&mp.m_os.waitsemacount) as unsafe::Pointer)
    if ret != 0 and ret != ESRCH {
        systemstack(function() {
            print("thrwakeup addr=", &mp.m_os.waitsemacount, " sem=", mp.m_os.waitsemacount, " ret=", ret, "\n")
        })
    }
}

// May run with m.p==nil, so write barriers are not allowed.
//x:nowritebarrier
function newosproc(mutable mp: &M_inner) {
    let stk = mp.g0.stack.hi as unsafe::Pointer
    if false {
        print("newosproc stk=", stk, " m=", mp, " g=", mp.g0, " id=", mp.id, " ostk=", &mp, "\n")
    }
    let mutable uc = Ucontextt {}
    getcontext((&uc) as unsafe::Pointer)
    uc.uc_flags = UC_SIGMASK | UC_CPU
    uc.uc_link = nil
    uc.uc_sigmask = sigset_all
    let mutable oset = Sigset {}
    sigprocmask(SIG_SETMASK, &sigset_all, &oset)
    lwp_mcontext_init(&uc.uc_mcontext, stk, mp, mp.g0, abi::func_pcabi0(netbsd_mstart))
    let ret = retry_on_eagain(function() -> int32 {
        let errno = lwp_create((&uc) as unsafe::Pointer, LWP_DETACHED, (&mp.procid) as unsafe::Pointer)
        return -errno
    })
    sigprocmask(SIG_SETMASK, &oset, nil)
    if ret != 0 {
        print("runtime: failed to create new OS thread (have ", mcount() - 1, " already; errno=", ret, ")\n")
        if ret == EAGAIN {
            println("runtime: may need to increase max user processes (ulimit -p)")
        }
        throw("runtime.newosproc")
    }
}

//x:linkname netbsd_mstart runtime.netbsdMstart
// mstart is the entry-point for new Ms.
// It is written in assembly, uses ABI0, is marked TOPFRAME, and calls netbsdMstart0.
extern function netbsd_mstart()

//x:linkname netbsd_mstart0 runtime.netbsdMstart0
// netbsd_mstart0 is the function call that starts executing a newly
// created thread. On NetBSD, a new thread inherits the signal stack
// of the creating thread. That confuses minit, so we remove that
// signal stack here before calling the regular mstart. It's a bit
// baroque to remove a signal stack here only to add one in minit, but
// it's a simple change that keeps NetBSD working like other OS's.
// At this point all signals are blocked, so there is no race.
//x:nosplit
function netbsd_mstart0() {
    let mutable st = Stackt { ss_flags: SS_DISABLE }
    sigaltstack(&st, nil)
    mstart0()
}

function osinit() {
    num_cpu_startup = get_cpu_count()
    if phys_page_size_inner == 0 {
        phys_page_size_inner = get_page_size()
    }
}

let mutable urandom_dev = "/dev/urandom\x00" as [byte]

//x:linkname read_random runtime.readRandom
//x:nosplit
function read_random(mutable r: [byte]) -> integer {
    let fd = open_inner(&urandom_dev[0], 0, 0)
    let n = read_inner(fd, (&r[0]) as unsafe::Pointer, r.length() as int32)
    closefd(fd)
    return n as integer
}

function goenvs() {
    goenvs_unix()
}

// Called to initialize a new m (including the bootstrap m).
// Called on the parent thread (main thread in case of bootstrap), can allocate memory.
function mpreinit(mutable mp: &M_inner) {
    mp.gsignal = malg(32 * 1024)
    mp.gsignal.m = mp
}

// Called to initialize a new m (including the bootstrap m).
// Called on the new thread, cannot allocate memory.
function minit() {
    let mutable gp = getg_inner()
    gp.m.procid = lwp_self() as uint64
    signalstack(&gp.m.gsignal.stack)
    gp.m.new_sigstack = true
    minit_signal_mask()
}

// Called from dropm to undo the effect of an minit.
//x:nosplit
function unminit() {
    unminit_signals()
}

// Called from mexit, but not from dropm, to undo the effect of thread-owned
// resources in minit, semacreate, or elsewhere. Do not take locks after calling this.
// This always runs without a P, so //go:nowritebarrierrec is required.
//x:nowritebarrierrec
function mdestroy(mp: &M_inner) {
}

extern function sigtramp()

struct Sigactiont {
    sa_sigaction: uintptr,
    sa_mask: Sigset,
    sa_flags: int32,
}

//x:nosplit
//x:nowritebarrierrec
function setsig(i: uint32, mutable fn: uintptr) {
    let mutable sa = Sigactiont {}
    sa.sa_flags = SA_SIGINFO | SA_ONSTACK | SA_RESTART
    sa.sa_mask = sigset_all
    if fn == abi::func_pcabi_internal(sighandler) {
        fn = abi::func_pcabi0(sigtramp)
    }
    sa.sa_sigaction = fn
    sigaction(i, &sa, nil)
}

//x:nosplit
//x:nowritebarrierrec
function setsigstack(i: uint32) {
    throw("setsigstack")
}

//x:nosplit
//x:nowritebarrierrec
function getsig(i: uint32) -> uintptr {
    let mutable sa = Sigactiont {}
    sigaction(i, nil, &sa)
    return sa.sa_sigaction
}

//x:linkname set_signalstack_sp runtime.setSignalstackSP
// set_signalstack_sp sets the ss_sp field of a stackt.
//x:nosplit
function set_signalstack_sp(mutable s: &Stackt, sp: uintptr) {
    s.ss_sp = sp
}

//x:nosplit
//x:nowritebarrierrec
function sigaddset(mutable mask: &Sigset, i: integer) {
    mask.bits[(i - 1) / 32] |= 1 << (((i as uint32) - 1) & 31)
}

function sigdelset(mutable mask: &Sigset, i: integer) {
    mask.bits[(i - 1) / 32] &= ~(1 << (((i as uint32) - 1) & 31))
}

//x:nosplit
function (c: &Sigctxt).fixsigcode(sig: uint32) {
}

//x:linkname set_process_cpu_profiler runtime.setProcessCPUProfiler
function set_process_cpu_profiler(hz: int32) {
    set_process_cpu_profiler_timer(hz)
}

//x:linkname set_thread_cpu_profiler runtime.setThreadCPUProfiler
function set_thread_cpu_profiler(hz: int32) {
    set_thread_cpu_profiler_hz(hz)
}

//x:linkname valid_sigprof runtime.validSIGPROF
//x:nosplit
function valid_sigprof(mp: &M_inner, c: &Sigctxt) -> boolean {
    return true
}

function sysargs(argc: int32, argv: &&byte) {
    let mutable n = argc + 1
    while argv_index(argv, n) != nil {
        n += 1
    }
    n += 1
    let auxvp = add(argv as unsafe::Pointer, (n as uintptr) * goarch::PTR_SIZE) as &[uintptr; 1 << 28]
    let pairs = sysauxv(auxvp[..])
    auxv = auxvp[..<pairs * 2].clip()
}

const AT_NULL = 0

const AT_PAGESZ = 6

function sysauxv(auxv: [uintptr]) -> integer {
    let mutable i: integer = 0
    {
        i = 0
        while auxv[i] != AT_NULL {
            let tag = auxv[i]
            let val = auxv[i + 1]
            when tag is {
                AT_PAGESZ => {
                    phys_page_size_inner = val
                }
            }
            i += 2
        }
    }
    return i / 2
}

// raise sends signal to the calling thread.
// It must be nosplit because it is used by the signal handler before
// it definitely has a Go stack.
//x:nosplit
function raise(sig: uint32) {
    lwp_kill(lwp_self(), sig as integer)
}

//x:linkname signal_m runtime.signalM
function signal_m(mp: &M_inner, sig: integer) {
    lwp_kill(mp.procid as int32, sig)
}

// SIG_PER_THREAD_SYSCALL is only used on linux, so we assign a bogus signal
// number.
const SIG_PER_THREAD_SYSCALL = 1 << 31

//x:linkname run_per_thread_syscall runtime.runPerThreadSyscall
//x:nosplit
function run_per_thread_syscall() {
    throw("runPerThreadSyscall only valid on linux")
}

//x:nowritebarrierrec
//x:nosplit
function libpreinit() {
}

//x:nowritebarrierrec
//x:nosplit
function newosproc0(stacksize: uintptr, fn: unsafe::Pointer) {
    throw("bad newosproc0")
}
