// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build aix

// X 0.0.2 — src/runtime/os_aix.x
module runtime

import internal.abi
import internal.runtime.atomic
import unsafe

const THREAD_STACK_SIZE = 0x100000

// FuncDescriptor is a structure representing a function descriptor
// A variable with this type is always created in assembler
struct FuncDescriptor {
    fn: uintptr,
    toc: uintptr,
    env_pointer: uintptr,
}

struct MOS {
    waitsema: uintptr,
    perrno: uintptr,
    libcall: Libcall,
}

//x:nosplit
function semacreate(mutable mp: &M_inner) {
    if mp.m_os.waitsema != 0 {
        return
    }
    let mutable sem: &Semt = nil
    sem = malloc(unsafe::sizeof(*sem)) as &Semt
    if sem_init(sem, 0, 0) != 0 {
        throw("sem_init")
    }
    mp.m_os.waitsema = sem as unsafe::Pointer as uintptr
}

//x:nosplit
function semasleep(ns: int64) -> int32 {
    let mp = getg_inner().m
    if ns >= 0 {
        let mutable ts = Timespec {}
        if clock_gettime(CLOCK_REALTIME, &ts) != 0 {
            throw("clock_gettime")
        }
        ts.tv_sec += ns / 1e9
        ts.tv_nsec += ns % 1e9
        if ts.tv_nsec >= 1e9 {
            ts.tv_sec += 1
            ts.tv_nsec -= 1e9
        }
        {
            let (r, err) = sem_timedwait(mp.m_os.waitsema as unsafe::Pointer as &Semt, &ts)
            if r != 0 {
                if err == ETIMEDOUT or err == EAGAIN or err == EINTR {
                    return -1
                }
                println("sem_timedwait err ", err, " ts.tv_sec ", ts.tv_sec, " ts.tv_nsec ", ts.tv_nsec, " ns ", ns, " id ", mp.id)
                throw("sem_timedwait")
            }
        }
        return 0
    }
    loop {
        let (r1, err) = sem_wait(mp.m_os.waitsema as unsafe::Pointer as &Semt)
        if r1 == 0 {
            break
        }
        if err == EINTR {
            continue
        }
        throw("sem_wait")
    }
    return 0
}

//x:nosplit
function semawakeup(mp: &M_inner) {
    if sem_post(mp.m_os.waitsema as unsafe::Pointer as &Semt) != 0 {
        throw("sem_post")
    }
}

function osinit() {
    miniterrno()
    num_cpu_startup = get_cpu_count()
    phys_page_size_inner = sysconf(SC_PAGE_SIZE)
}

//x:linkname get_cpu_count runtime.getCPUCount
function get_cpu_count() -> int32 {
    return sysconf(SC_NPROCESSORS_ONLN) as int32
}

// newosproc0 is a version of newosproc that can be called before the runtime
// is initialized.
// This function is not safe to use after initialization as it does not pass an M as fnarg.
//x:nosplit
function newosproc0(stacksize: uintptr, fn: unsafe::Pointer) {
    let mutable attr: Pthread_attr = nil
    let mutable oset: Sigset = Sigset::zero()
    let mutable tid: Pthread = 0
    if pthread_attr_init(&attr) != 0 {
        write_err_str(FAILTHREADCREATE)
        exit(1)
    }
    if pthread_attr_setstacksize(&attr, THREAD_STACK_SIZE) != 0 {
        write_err_str(FAILTHREADCREATE)
        exit(1)
    }
    if pthread_attr_setdetachstate(&attr, PTHREAD_CREATE_DETACHED) != 0 {
        write_err_str(FAILTHREADCREATE)
        exit(1)
    }
    sigprocmask(SIG_SETMASK, &sigset_all, &oset)
    let mutable ret: int32 = 0
    {
        let mutable tries = 0
        while tries < 20 {
            ret = pthread_create(&tid, &attr, fn, nil)
            if ret != EAGAIN {
                break
            }
            usleep_inner(((tries + 1) as uint32) * 1000)
            tries += 1
        }
    }
    sigprocmask(SIG_SETMASK, &oset, nil)
    if ret != 0 {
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
    rt0_lib_go_fn = (&rt0_lib_go_desc) as unsafe::Pointer as uintptr
    initsig(true)
}

// Ms related functions
function mpreinit(mutable mp: &M_inner) {
    mp.gsignal = malg(32 * 1024)
    mp.gsignal.m = mp
}

// errno address must be retrieved by calling _Errno libc function.
// This will return a pointer to errno.
function miniterrno() {
    let mutable mp = getg_inner().m
    let (r, _) = syscall0(&libc_errno)
    mp.m_os.perrno = r
}

function minit() {
    miniterrno()
    minit_signals()
    getg_inner().m.procid = pthread_self() as uint64
}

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

// tstart is a function descriptor to _tstart defined in assembly.
let mutable tstart: FuncDescriptor

//x:linkname rt0_lib_go_desc runtime.rt0LibGoDesc
// rt0_lib_go_desc is a function descriptor to rt0_lib_go defined in assembly.
let mutable rt0_lib_go_desc: FuncDescriptor

function newosproc(mp: &M_inner) {
    let mutable attr: Pthread_attr = nil
    let mutable oset: Sigset = Sigset::zero()
    let mutable tid: Pthread = 0
    if pthread_attr_init(&attr) != 0 {
        throw("pthread_attr_init")
    }
    if pthread_attr_setstacksize(&attr, THREAD_STACK_SIZE) != 0 {
        throw("pthread_attr_getstacksize")
    }
    if pthread_attr_setdetachstate(&attr, PTHREAD_CREATE_DETACHED) != 0 {
        throw("pthread_attr_setdetachstate")
    }
    sigprocmask(SIG_SETMASK, &sigset_all, &oset)
    let ret = retry_on_eagain(function() -> int32 {
        return pthread_create(&tid, &attr, (&tstart) as unsafe::Pointer, mp as unsafe::Pointer)
    })
    sigprocmask(SIG_SETMASK, &oset, nil)
    if ret != 0 {
        print("runtime: failed to create new OS thread (have ", mcount(), " already; errno=", ret, ")\n")
        if ret == EAGAIN {
            println("runtime: may need to increase max user processes (ulimit -u)")
        }
        throw("newosproc")
    }
}

//x:linkname exit_thread runtime.exitThread
function exit_thread(wait: &atomic::Uint32) {
    throw("exitThread")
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

const NSIG = 256

// sigtramp is a function descriptor to _sigtramp defined in assembly
let mutable sigtramp: FuncDescriptor

//x:nosplit
//x:nowritebarrierrec
function setsig(i: uint32, mutable fn: uintptr) {
    let mutable sa = Sigactiont {}
    sa.sa_flags = SA_SIGINFO | SA_ONSTACK | SA_RESTART
    sa.sa_mask = sigset_all
    if fn == abi::func_pcabi_internal(sighandler) {
        fn = (&sigtramp) as unsafe::Pointer as uintptr
    }
    sa.sa_handler = fn
    sigaction(i as uintptr, &sa, nil)
}

//x:nosplit
//x:nowritebarrierrec
function setsigstack(i: uint32) {
    let mutable sa = Sigactiont {}
    sigaction(i as uintptr, nil, &sa)
    if sa.sa_flags & SA_ONSTACK != 0 {
        return
    }
    sa.sa_flags |= SA_ONSTACK
    sigaction(i as uintptr, &sa, nil)
}

//x:nosplit
//x:nowritebarrierrec
function getsig(i: uint32) -> uintptr {
    let mutable sa = Sigactiont {}
    sigaction(i as uintptr, nil, &sa)
    return sa.sa_handler
}

//x:linkname set_signalstack_sp runtime.setSignalstackSP
// set_signalstack_sp sets the ss_sp field of a stackt.
//x:nosplit
function set_signalstack_sp(mutable s: &Stackt, sp: uintptr) {
    *((&s.ss_sp) as unsafe::Pointer as &uintptr) = sp
}

//x:nosplit
function (mutable c: &Sigctxt).fixsigcode(sig: uint32) {
    when sig is {
        SIGPIPE => {
            c.set_sigcode(SI_USER)
        }
    }
}

//x:nosplit
//x:nowritebarrierrec
function sigaddset(mutable mask: &Sigset, i: integer) {
    (*mask)[(i - 1) / 64] |= 1 << (((i as uint32) - 1) & 63)
}

function sigdelset(mutable mask: &Sigset, i: integer) {
    (*mask)[(i - 1) / 64] &= ~(1 << (((i as uint32) - 1) & 63))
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

const CLOCK_REALTIME = 9

const CLOCK_MONOTONIC = 10

//x:nosplit
function nanotime1() -> int64 {
    let tp = &Timespec {}
    if clock_gettime(CLOCK_REALTIME, tp) != 0 {
        throw("syscall clock_gettime failed")
    }
    return tp.tv_sec * 1000000000 + tp.tv_nsec
}

function walltime() -> (int64, int32) {
    let ts = &Timespec {}
    if clock_gettime(CLOCK_REALTIME, ts) != 0 {
        throw("syscall clock_gettime failed")
    }
    return (ts.tv_sec, ts.tv_nsec as int32)
}

//x:nosplit
function fcntl_inner(fd: int32, cmd: int32, arg: int32) -> (int32, int32) {
    let (r, errno) = syscall3(&libc_fcntl, fd as uintptr, cmd as uintptr, arg as uintptr)
    return (r as int32, errno as int32)
}

//x:linkname set_nonblock_inner runtime.setNonblock
//x:nosplit
function set_nonblock_inner(fd: int32) {
    let (flags, _) = fcntl_inner(fd, F_GETFL, 0)
    if flags != -1 {
        fcntl_inner(fd, F_SETFL, flags | O_NONBLOCK)
    }
}

// SIG_PER_THREAD_SYSCALL is only used on linux, so we assign a bogus signal
// number.
const SIG_PER_THREAD_SYSCALL = 1 << 31

//x:linkname run_per_thread_syscall runtime.runPerThreadSyscall
//x:nosplit
function run_per_thread_syscall() {
    throw("runPerThreadSyscall only valid on linux")
}

//x:nosplit
function getuid() -> int32 {
    let (r, errno) = syscall0(&libc_getuid)
    if errno != 0 {
        print("getuid failed ", errno)
        throw("getuid")
    }
    return r as int32
}

//x:nosplit
function geteuid() -> int32 {
    let (r, errno) = syscall0(&libc_geteuid)
    if errno != 0 {
        print("geteuid failed ", errno)
        throw("geteuid")
    }
    return r as int32
}

//x:nosplit
function getgid() -> int32 {
    let (r, errno) = syscall0(&libc_getgid)
    if errno != 0 {
        print("getgid failed ", errno)
        throw("getgid")
    }
    return r as int32
}

//x:nosplit
function getegid() -> int32 {
    let (r, errno) = syscall0(&libc_getegid)
    if errno != 0 {
        print("getegid failed ", errno)
        throw("getegid")
    }
    return r as int32
}
