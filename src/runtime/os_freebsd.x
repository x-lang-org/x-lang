// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/runtime/os_freebsd.x
module runtime

import internal.abi
import internal.goarch
import unsafe

struct MOS {
    waitsema: uint32,
}

//x:noescape
extern function thr_new(param: &Thrparam, size: int32) -> int32

//x:noescape
extern function sigaltstack(new: &Stackt, old: &Stackt)

//x:noescape
extern function sigprocmask(how: int32, new: &Sigset, old: &Sigset)

//x:noescape
extern function setitimer(mode: int32, new: &Itimerval, old: &Itimerval)

//x:noescape
extern function sysctl(mib: &uint32, miblen: uint32, out: &byte, size: &uintptr, dst: &byte, ndst: uintptr) -> int32

extern function raiseproc(sig: uint32)

extern function thr_self() -> Thread

extern function thr_kill(tid: Thread, sig: integer)

//x:noescape
extern function sys_umtx_op(addr: &uint32, mode: int32, val: uint32, uaddr1: uintptr, ut: &Umtx_time) -> int32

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

const CTL_HW = 6

const HW_PAGESIZE = 7

let mutable sigset_all = Sigset { bits: ([uint32; 4]) { ~(0 as uint32), ~(0 as uint32), ~(0 as uint32), ~(0 as uint32) } }

const CTL_QUERY = 0

const CTL_QUERY_MIB = 3

// sysctlnametomib fill mib with dynamically assigned sysctl entries of name,
// return count of effected mib slots, return 0 on error.
function sysctlnametomib(mutable name: [byte], mib: &[uint32; CTL_MAXNAME]) -> uint32 {
    let mutable oid = ([uint32; 2]) { CTL_QUERY, CTL_QUERY_MIB }
    let mutable miblen = CTL_MAXNAME as uintptr
    if sysctl(&oid[0], 2, mib as unsafe::Pointer as &byte, &miblen, (&name[0]) as unsafe::Pointer as &byte, name.length() as uintptr) < 0 {
        return 0
    }
    miblen /= unsafe::sizeof(0 as uint32)
    if miblen <= 0 {
        return 0
    }
    return miblen as uint32
}

const CPU_CURRENT_PID = -1

//x:noescape
extern function cpuset_getaffinity(level: integer, which: integer, id: int64, size: integer, mask: &byte) -> int32

//x:linkname get_cpu_count runtime.getCPUCount
//x:systemstack
function get_cpu_count() -> int32 {
    // Use a large buffer for the CPU mask. We're on the system
    // stack, so this is fine, and we can't allocate memory for a
    // dynamically-sized buffer at this point.
    const MAX_CP_US = 64 * 1024
    let mutable mask: [byte; MAX_CP_US / 8] = ([byte; 8192])::zero()
    let mutable mib: [uint32; CTL_MAXNAME] = ([uint32; 24])::zero()
    let miblen = sysctlnametomib("kern.smp.maxcpus" as [byte], &mib)
    if miblen == 0 {
        return 1
    }
    let mutable dstsize = 4 as uintptr
    let mutable maxcpus = 0 as uint32
    if sysctl(&mib[0], miblen, (&maxcpus) as unsafe::Pointer as &byte, &dstsize, nil, 0) != 0 {
        return 1
    }
    let mutable mask_size = ((maxcpus + 7) as integer) / 8
    if mask_size < goarch::PTR_SIZE {
        mask_size = goarch::PTR_SIZE
    }
    if mask_size > mask.length() {
        mask_size = mask.length()
    }
    if cpuset_getaffinity(CPU_LEVEL_WHICH, CPU_WHICH_PID, CPU_CURRENT_PID, mask_size, (&mask[0]) as unsafe::Pointer as &byte) != 0 {
        return 1
    }
    let mutable n = 0 as int32
    for v in mask[..<mask_size] {
        while v != 0 {
            n += (v & 1) as int32
            v >>= 1
        }
    }
    if n == 0 {
        return 1
    }
    return n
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
function futexsleep(addr: &uint32, val: uint32, ns: int64) {
    systemstack(function() {
        futexsleep1(addr, val, ns)
    })
}

function futexsleep1(addr: &uint32, val: uint32, ns: int64) {
    let mutable utp: &Umtx_time = nil
    if ns >= 0 {
        let mutable ut = Umtx_time {}
        ut.clockid = CLOCK_MONOTONIC
        ut.timeout.set_nsec(ns)
        utp = &ut
    }
    let ret = sys_umtx_op(addr, UMTX_OP_WAIT_UINT_PRIVATE, val, unsafe::sizeof(*utp), utp)
    if ret >= 0 or ret == -EINTR or ret == -ETIMEDOUT {
        return
    }
    print("umtx_wait addr=", addr, " val=", val, " ret=", ret, "\n")
    *(0x1005 as uintptr as unsafe::Pointer as &int32) = 0x1005
}

//x:nosplit
function futexwakeup(addr: &uint32, cnt: uint32) {
    let ret = sys_umtx_op(addr, UMTX_OP_WAKE_PRIVATE, cnt, 0, nil)
    if ret >= 0 {
        return
    }
    systemstack(function() {
        print("umtx_wake_addr=", addr, " ret=", ret, "\n")
    })
}

extern function thr_start()

// May run with m.p==nil, so write barriers are not allowed.
//x:nowritebarrier
function newosproc(mutable mp: &M_inner) {
    let stk = mp.g0.stack.hi as unsafe::Pointer
    if false {
        print("newosproc stk=", stk, " m=", mp, " g=", mp.g0, " thr_start=", abi::func_pcabi0(thr_start), " id=", mp.id, " ostk=", &mp, "\n")
    }
    let mutable param = Thrparam {
        start_func: abi::func_pcabi0(thr_start),
        arg: mp as unsafe::Pointer,
        stack_base: mp.g0.stack.lo,
        stack_size: (stk as uintptr) - mp.g0.stack.lo,
        child_tid: nil,
        parent_tid: nil,
        tls_base: (&mp.tls[0]) as unsafe::Pointer,
        tls_size: unsafe::sizeof(mp.tls),
    }
    let mutable oset = Sigset {}
    sigprocmask(SIG_SETMASK, &sigset_all, &oset)
    let ret = retry_on_eagain(function() -> int32 {
        let errno = thr_new(&param, unsafe::sizeof(param) as int32)
        return -errno
    })
    sigprocmask(SIG_SETMASK, &oset, nil)
    if ret != 0 {
        print("runtime: failed to create new OS thread (have ", mcount(), " already; errno=", ret, ")\n")
        throw("newosproc")
    }
}

// Version of newosproc that doesn't require a valid G.
//x:nosplit
function newosproc0(stacksize: uintptr, fn: unsafe::Pointer) {
    let stack = sys_alloc(stacksize, &memstats.stacks_sys, "OS thread stack")
    if stack == nil {
        write_err_str(FAILALLOCATESTACK)
        exit(1)
    }
    let mutable param = Thrparam {
        start_func: fn as uintptr,
        arg: nil,
        stack_base: stack as uintptr,
        stack_size: stacksize,
        child_tid: nil,
        parent_tid: nil,
        tls_base: (&m0.tls[0]) as unsafe::Pointer,
        tls_size: unsafe::sizeof(m0.tls),
    }
    let mutable oset = Sigset {}
    sigprocmask(SIG_SETMASK, &sigset_all, &oset)
    let ret = thr_new(&param, unsafe::sizeof(param) as int32)
    sigprocmask(SIG_SETMASK, &oset, nil)
    if ret < 0 {
        write_err_str(FAILTHREADCREATE)
        exit(1)
    }
}

// Called to do synchronous initialization of Go code built with
// -buildmode=c-archive or -buildmode=c-shared.
// None of the Go runtime is initialized.
//x:nosplit
//x:nowritebarrierrec
function libpreinit() {
    initsig(true)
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
    getg_inner().m.procid = thr_self() as uint64
    {
        let gp = getg_inner()
        if not isarchive and not islibrary and gp.m == &m0 and gp == gp.m.g0 {
            let mutable st = Stackt { ss_flags: SS_DISABLE }
            sigaltstack(&st, nil)
        }
    }
    minit_signals()
}

// Called from dropm to undo the effect of an minit.
//x:nosplit
function unminit() {
    unminit_signals()
    getg_inner().m.procid = 0
}

// Called from exitm, but not from drop, to undo the effect of thread-owned
// resources in minit, semacreate, or elsewhere. Do not take locks after calling this.
function mdestroy(mp: &M_inner) {
}

extern function sigtramp()

struct Sigactiont {
    sa_handler: uintptr,
    sa_flags: int32,
    sa_mask: Sigset,
}

//x:nosplit
//x:nowritebarrierrec
function setsigstack(i: uint32) {
    let mutable sa = Sigactiont {}
    sigaction(i, nil, &sa)
    if sa.sa_flags & SA_ONSTACK != 0 {
        return
    }
    sa.sa_flags |= SA_ONSTACK
    sigaction(i, &sa, nil)
}

//x:nosplit
//x:nowritebarrierrec
function getsig(i: uint32) -> uintptr {
    let mutable sa = Sigactiont {}
    sigaction(i, nil, &sa)
    return sa.sa_handler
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

const AT_PLATFORM = 15

const AT_TIMEKEEP = 22

const AT_HWCAP = 25

const AT_HWCAP2 = 26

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
                AT_TIMEKEEP => {
                    timekeep_shared_page = val as unsafe::Pointer as &VdsoTimekeep
                }
            }
            archauxv(tag, val)
            i += 2
        }
    }
    return i / 2
}

//x:linkname sys_sigaction runtime.sysSigaction
// sys_sigaction calls the sigaction system call.
//x:nosplit
function sys_sigaction(sig: uint32, new: &Sigactiont, old: &Sigactiont) {
    if asm_sigaction(sig as uintptr, new, old) != 0 {
        systemstack(function() {
            throw("sigaction failed")
        })
    }
}

//x:linkname fix_sigaction_for_cgo runtime.fixSigactionForCgo
// fix_sigaction_for_cgo is needed for Linux.
//x:nosplit
function fix_sigaction_for_cgo(new: &Sigactiont) {
}

//x:linkname asm_sigaction runtime.asmSigaction
// asm_sigaction is implemented in assembly.
//x:noescape
extern function asm_sigaction(sig: uintptr, new: &Sigactiont, old: &Sigactiont) -> int32

// raise sends a signal to the calling thread.
// It must be nosplit because it is used by the signal handler before
// it definitely has a Go stack.
//x:nosplit
function raise(sig: uint32) {
    thr_kill(thr_self(), sig as integer)
}

//x:linkname signal_m runtime.signalM
function signal_m(mp: &M_inner, sig: integer) {
    thr_kill(mp.procid as Thread, sig)
}

// SIG_PER_THREAD_SYSCALL is only used on linux, so we assign a bogus signal
// number.
const SIG_PER_THREAD_SYSCALL = 1 << 31

//x:linkname run_per_thread_syscall runtime.runPerThreadSyscall
//x:nosplit
function run_per_thread_syscall() {
    throw("runPerThreadSyscall only valid on linux")
}
