// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/os_dragonfly.go
module runtime

import internal.abi
import internal.goarch
import unsafe

const NSIG = 33

const SI_USER = 0

const SS_DISABLE = 4

const SIG_BLOCK = 1

const SIG_UNBLOCK = 2

const SIG_SETMASK = 3

struct MOS {
    waitsema: uint32,
}

//go:noescape
extern function lwp_create(param: &Lwpparams) -> int32

//go:noescape
extern function sigaltstack(new: &Stackt, old: &Stackt)

//go:noescape
extern function sigaction(sig: uint32, new: &Sigactiont, old: &Sigactiont)

//go:noescape
extern function sigprocmask(how: int32, new: &Sigset, old: &Sigset)

//go:noescape
extern function setitimer(mode: int32, new: &Itimerval, old: &Itimerval)

//go:noescape
extern function sysctl(mib: &uint32, miblen: uint32, out: &byte, size: &uintptr, dst: &byte, ndst: uintptr) -> int32

extern function raiseproc(sig: uint32)

extern function lwp_gettid() -> int32

extern function lwp_kill(pid: int32, tid: int32, sig: integer)

//go:noescape
extern function sys_umtx_sleep(addr: &uint32, val: int32, timeout: int32) -> int32

//go:noescape
extern function sys_umtx_wakeup(addr: &uint32, val: int32) -> int32

extern function osyield()

//go:nosplit
function osyield_no_g() {
    osyield()
}

extern function kqueue() -> int32

//go:noescape
extern function kevent(kq: int32, ch: &Keventt, nch: int32, ev: &Keventt, nev: int32, ts: &Timespec) -> int32

extern function pipe2(flags: int32) -> (int32, int32, int32)

extern function fcntl(fd: int32, cmd: int32, arg: int32) -> (int32, int32)

extern function issetugid() -> int32

const CTL_HW = 6

const HW_NCPU = 3

const HW_PAGESIZE = 7

let mutable sigset_all = Sigset { bits: ([uint32; 4]) { ~(0 as uint32), ~(0 as uint32), ~(0 as uint32), ~(0 as uint32) } }

//go:linkname get_cpu_count runtime.getCPUCount
function get_cpu_count() -> int32 {
    let mutable mib = ([uint32; 2]) { CTL_HW, HW_NCPU }
    let mutable out = 0 as uint32
    let mutable nout = unsafe::sizeof(out)
    let ret = sysctl(&mib[0], 2, (&out) as unsafe::Pointer as &byte, &nout, nil, 0)
    if ret >= 0 {
        return out as int32
    }
    return 1
}

//go:linkname get_page_size runtime.getPageSize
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

//go:nosplit
function futexsleep(addr: &uint32, val: uint32, ns: int64) {
    systemstack(function() {
        futexsleep1(addr, val, ns)
    })
}

function futexsleep1(addr: &uint32, val: uint32, ns: int64) {
    let mutable timeout: int32 = 0
    if ns >= 0 {
        timeout = (ns / 1000) as int32
        if timeout == 0 {
            timeout = 1
        }
    }
    let ret = sys_umtx_sleep(addr, val as int32, timeout)
    if ret >= 0 or ret == -EINTR or ret == -EAGAIN or ret == -EBUSY {
        return
    }
    print("umtx_sleep addr=", addr, " val=", val, " ret=", ret, "\n")
    *(0x1005 as uintptr as unsafe::Pointer as &int32) = 0x1005
}

//go:nosplit
function futexwakeup(addr: &uint32, cnt: uint32) {
    let ret = sys_umtx_wakeup(addr, cnt as int32)
    if ret >= 0 {
        return
    }
    systemstack(function() {
        print("umtx_wake_addr=", addr, " ret=", ret, "\n")
        *(0x1006 as uintptr as unsafe::Pointer as &int32) = 0x1006
    })
}

extern function lwp_start(_: uintptr)

// May run with m.p==nil, so write barriers are not allowed.
//go:nowritebarrier
function newosproc(mutable mp: &M) {
    let stk = mp.g0.stack.hi as unsafe::Pointer
    if false {
        print("newosproc stk=", stk, " m=", mp, " g=", mp.g0, " lwp_start=", abi::func_pcabi0(lwp_start), " id=", mp.id, " ostk=", &mp, "\n")
    }
    let mutable oset = Sigset {}
    sigprocmask(SIG_SETMASK, &sigset_all, &oset)
    let mutable params = Lwpparams {
        start_func: abi::func_pcabi0(lwp_start),
        arg: mp as unsafe::Pointer,
        stack: stk as uintptr,
        tid1: nil,
        tid2: nil,
    }
    retry_on_eagain(function() -> int32 {
        lwp_create(&params)
        return 0
    })
    sigprocmask(SIG_SETMASK, &oset, nil)
}

function osinit() {
    num_cpu_startup = get_cpu_count()
    if phys_page_size == 0 {
        phys_page_size = get_page_size()
    }
}

let mutable urandom_dev = "/dev/urandom\x00" as [byte]

//go:linkname read_random runtime.readRandom
//go:nosplit
function read_random(mutable r: [byte]) -> integer {
    let fd = open(&urandom_dev[0], 0, 0)
    let n = read(fd, (&r[0]) as unsafe::Pointer, r.length() as int32)
    closefd(fd)
    return n as integer
}

function goenvs() {
    goenvs_unix()
}

// Called to initialize a new m (including the bootstrap m).
// Called on the parent thread (main thread in case of bootstrap), can allocate memory.
function mpreinit(mutable mp: &M) {
    mp.gsignal = malg(32 * 1024)
    mp.gsignal.m = mp
}

// Called to initialize a new m (including the bootstrap m).
// Called on the new thread, cannot allocate memory.
function minit() {
    getg().m.procid = lwp_gettid() as uint64
    minit_signals()
}

// Called from dropm to undo the effect of an minit.
//go:nosplit
function unminit() {
    unminit_signals()
    getg().m.procid = 0
}

// Called from mexit, but not from dropm, to undo the effect of thread-owned
// resources in minit, semacreate, or elsewhere. Do not take locks after calling this.
// This always runs without a P, so //go:nowritebarrierrec is required.
//go:nowritebarrierrec
function mdestroy(mp: &M) {
}

extern function sigtramp()

struct Sigactiont {
    sa_sigaction: uintptr,
    sa_flags: int32,
    sa_mask: Sigset,
}

//go:nosplit
//go:nowritebarrierrec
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

//go:nosplit
//go:nowritebarrierrec
function setsigstack(i: uint32) {
    throw("setsigstack")
}

//go:nosplit
//go:nowritebarrierrec
function getsig(i: uint32) -> uintptr {
    let mutable sa = Sigactiont {}
    sigaction(i, nil, &sa)
    return sa.sa_sigaction
}

//go:linkname set_signalstack_sp runtime.setSignalstackSP
// set_signalstack_sp sets the ss_sp field of a stackt.
//go:nosplit
function set_signalstack_sp(mutable s: &Stackt, sp: uintptr) {
    s.ss_sp = sp
}

//go:nosplit
//go:nowritebarrierrec
function sigaddset(mutable mask: &Sigset, i: integer) {
    mask.bits[(i - 1) / 32] |= 1 << (((i as uint32) - 1) & 31)
}

function sigdelset(mutable mask: &Sigset, i: integer) {
    mask.bits[(i - 1) / 32] &= ~(1 << (((i as uint32) - 1) & 31))
}

//go:nosplit
function (c: &Sigctxt).fixsigcode(sig: uint32) {
}

//go:linkname set_process_cpu_profiler runtime.setProcessCPUProfiler
function set_process_cpu_profiler(hz: int32) {
    set_process_cpu_profiler_timer(hz)
}

//go:linkname set_thread_cpu_profiler runtime.setThreadCPUProfiler
function set_thread_cpu_profiler(hz: int32) {
    set_thread_cpu_profiler_hz(hz)
}

//go:linkname valid_sigprof runtime.validSIGPROF
//go:nosplit
function valid_sigprof(mp: &M, c: &Sigctxt) -> boolean {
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
                    phys_page_size = val
                }
            }
            i += 2
        }
    }
    return i / 2
}

// raise sends a signal to the calling thread.
// It must be nosplit because it is used by the signal handler before
// it definitely has a Go stack.
//go:nosplit
function raise(sig: uint32) {
    lwp_kill(-1, lwp_gettid(), sig as integer)
}

//go:linkname signal_m runtime.signalM
function signal_m(mp: &M, sig: integer) {
    lwp_kill(-1, mp.procid as int32, sig)
}

// SIG_PER_THREAD_SYSCALL is only used on linux, so we assign a bogus signal
// number.
const SIG_PER_THREAD_SYSCALL = 1 << 31

//go:linkname run_per_thread_syscall runtime.runPerThreadSyscall
//go:nosplit
function run_per_thread_syscall() {
    throw("runPerThreadSyscall only valid on linux")
}

//go:nowritebarrierrec
//go:nosplit
function libpreinit() {
}

//go:nowritebarrierrec
//go:nosplit
function newosproc0(stacksize: uintptr, fn: unsafe::Pointer) {
    throw("bad newosproc0")
}
