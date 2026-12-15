// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/runtime/os_openbsd.x
module runtime

import internal.abi
import internal.runtime.atomic
import unsafe

struct MOS {
    waitsemacount: uint32,
}

const ESRCH = 3

const EWOULDBLOCK = EAGAIN

const ENOTSUP = 91

// From OpenBSD's sys/time.h
const CLOCK_REALTIME = 0

const CLOCK_VIRTUAL = 1

const CLOCK_PROF = 2

const CLOCK_MONOTONIC = 3

type Sigset = uint32

let mutable sigset_all = ~(0 as Sigset)

const CTL_HW = 6

const HW_NCPU = 3

const HW_PAGESIZE = 7

const HW_NCPUONLINE = 25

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

//x:linkname sysctl_uint64 runtime.sysctlUint64
function sysctl_uint64(mutable mib: [uint32]) -> (uint64, boolean) {
    let mutable out: uint64 = 0
    let mutable nout = unsafe::sizeof(out)
    let ret = sysctl(&mib[0], mib.length() as uint32, (&out) as unsafe::Pointer as &byte, &nout, nil, 0)
    if ret < 0 {
        return (0, false)
    }
    return (out, true)
}

//x:linkname internal_cpu_sysctl_uint64 internal/cpu.sysctlUint64
function internal_cpu_sysctl_uint64(mib: [uint32]) -> (uint64, boolean) {
    return sysctl_uint64(mib)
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
    {
        let (ps, ok) = sysctl_int([CTL_HW, HW_PAGESIZE])
        if ok {
            return ps as uintptr
        }
    }
    return 0
}

//x:nosplit
function semacreate(mp: &M_inner) {
}

//x:nosplit
function semasleep(ns: int64) -> int32 {
    let mutable gp = getg_inner()
    let mutable tsp: &Timespec = nil
    if ns >= 0 {
        let mutable ts = Timespec {}
        ts.set_nsec(ns + nanotime_inner())
        tsp = &ts
    }
    loop {
        let v = atomic::load(&gp.m.m_os.waitsemacount)
        if v > 0 {
            if atomic::cas(&gp.m.m_os.waitsemacount, v, v - 1) {
                return 0
            }
            continue
        }
        let ret = thrsleep((&gp.m.m_os.waitsemacount) as unsafe::Pointer as uintptr, CLOCK_MONOTONIC, tsp, 0, &gp.m.m_os.waitsemacount)
        if ret == EWOULDBLOCK {
            return -1
        }
    }
}

//x:nosplit
function semawakeup(mutable mp: &M_inner) {
    atomic::xadd(&mp.m_os.waitsemacount, 1)
    let ret = thrwakeup((&mp.m_os.waitsemacount) as unsafe::Pointer as uintptr, 1)
    if ret != 0 and ret != ESRCH {
        systemstack(function() {
            print("thrwakeup addr=", &mp.m_os.waitsemacount, " sem=", mp.m_os.waitsemacount, " ret=", ret, "\n")
        })
    }
}

// mstart_stub provides glue code to call mstart from pthread_create.
extern function mstart_stub()

// May run with m.p==nil, so write barriers are not allowed.
//x:nowritebarrierrec
function newosproc(mutable mp: &M_inner) {
    if false {
        print("newosproc m=", mp, " g=", mp.g0, " id=", mp.id, " ostk=", &mp, "\n")
    }
    let mutable attr: Pthreadattr = 0
    {
        let err = pthread_attr_init(&attr)
        if err != 0 {
            write_err_str(FAILTHREADCREATE)
            exit(1)
        }
    }
    let mutable stacksize: uintptr = 0
    if pthread_attr_getstacksize(&attr, &stacksize) != 0 {
        write_err_str(FAILTHREADCREATE)
        exit(1)
    }
    mp.g0.stack.hi = stacksize
    if pthread_attr_setdetachstate(&attr, PTHREAD_CREATE_DETACHED) != 0 {
        write_err_str(FAILTHREADCREATE)
        exit(1)
    }
    let mutable oset: Sigset = 0
    sigprocmask(SIG_SETMASK, &sigset_all, &oset)
    let err = retry_on_eagain(function() -> int32 {
        return pthread_create(&attr, abi::func_pcabi0(mstart_stub), mp as unsafe::Pointer)
    })
    sigprocmask(SIG_SETMASK, &oset, nil)
    if err != 0 {
        write_err_str(FAILTHREADCREATE)
        exit(1)
    }
    pthread_attr_destroy(&attr)
}

function osinit() {
    num_cpu_startup = get_cpu_count()
    phys_page_size_inner = get_page_size()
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
    let gsignal_size = (32 * 1024) as int32
    mp.gsignal = malg(gsignal_size)
    mp.gsignal.m = mp
}

// Called to initialize a new m (including the bootstrap m).
// Called on the new thread, can not allocate memory.
function minit() {
    getg_inner().m.procid = getthrid() as uint64
    minit_signals()
}

// Called from dropm to undo the effect of an minit.
//x:nosplit
function unminit() {
    unminit_signals()
    getg_inner().m.procid = 0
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
    sa_mask: uint32,
    sa_flags: int32,
}

//x:nosplit
//x:nowritebarrierrec
function setsig(i: uint32, mutable fn: uintptr) {
    let mutable sa = Sigactiont {}
    sa.sa_flags = SA_SIGINFO | SA_ONSTACK | SA_RESTART
    sa.sa_mask = sigset_all as uint32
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
    *mask |= 1 << ((i as uint32) - 1)
}

function sigdelset(mutable mask: &Sigset, i: integer) {
    *mask &= ~(1 << ((i as uint32) - 1))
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

//x:linkname os_stack_alloc runtime.osStackAlloc
function os_stack_alloc(s: &Mspan) {
    os_stack_remap(s, MAP_STACK)
}

//x:linkname os_stack_free runtime.osStackFree
function os_stack_free(s: &Mspan) {
    os_stack_remap(s, 0)
}

//x:linkname os_stack_remap runtime.osStackRemap
function os_stack_remap(mutable s: &Mspan, flags: int32) {
    let (a, err) = mmap_inner(s.base() as unsafe::Pointer, s.npages * PAGE_SIZE_inner_2, PROT_READ | PROT_WRITE, MAP_PRIVATE_inner | MAP_ANON_inner | MAP_FIXED_inner | flags, -1, 0)
    if err != 0 or a as uintptr != s.base() {
        print("runtime: remapping stack memory ", s.base() as Hex, " ", s.npages * PAGE_SIZE_inner_2, " a=", a, " err=", err, "\n")
        throw("remapping stack memory failed")
    }
}

//x:nosplit
function raise(sig: uint32) {
    thrkill(getthrid(), sig as integer)
}

//x:linkname signal_m runtime.signalM
function signal_m(mp: &M_inner, sig: integer) {
    thrkill(mp.procid as int32, sig)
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
