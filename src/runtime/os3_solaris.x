// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/runtime/os3_solaris.x
module runtime

import internal.abi
import internal.goarch
import internal.runtime.atomic
import unsafe

let mutable libc_errno: LibcFunc

let mutable libc_clock_gettime: LibcFunc

let mutable libc_exit: LibcFunc

let mutable libc_getcontext: LibcFunc

let mutable libc_kill: LibcFunc

let mutable libc_madvise: LibcFunc

let mutable libc_malloc: LibcFunc

let mutable libc_mmap: LibcFunc

let mutable libc_munmap: LibcFunc

let mutable libc_open: LibcFunc

let mutable libc_pthread_attr_destroy: LibcFunc

let mutable libc_pthread_attr_getstack: LibcFunc

let mutable libc_pthread_attr_init: LibcFunc

let mutable libc_pthread_attr_setdetachstate: LibcFunc

let mutable libc_pthread_attr_setstack: LibcFunc

let mutable libc_pthread_create: LibcFunc

let mutable libc_pthread_self: LibcFunc

let mutable libc_pthread_kill: LibcFunc

let mutable libc_raise: LibcFunc

let mutable libc_read: LibcFunc

let mutable libc_sched_yield: LibcFunc

let mutable libc_select: LibcFunc

let mutable libc_sem_init: LibcFunc

let mutable libc_sem_post: LibcFunc

let mutable libc_sem_reltimedwait_np: LibcFunc

let mutable libc_sem_wait: LibcFunc

let mutable libc_setitimer: LibcFunc

let mutable libc_sigaction: LibcFunc

let mutable libc_sigaltstack: LibcFunc

let mutable libc_sigprocmask: LibcFunc

let mutable libc_sysconf: LibcFunc

let mutable libc_usleep: LibcFunc

let mutable libc_write: LibcFunc

let mutable libc_pipe2: LibcFunc

let mutable sigset_all = Sigset { sigbits: ([uint32; 4]) { ~(0 as uint32), ~(0 as uint32), ~(0 as uint32), ~(0 as uint32) } }

//x:linkname get_page_size runtime.getPageSize
function get_page_size() -> uintptr {
    let n = sysconf(SC_PAGESIZE) as int32
    if n <= 0 {
        return 0
    }
    return n as uintptr
}

function osinit() {
    asmcgocall(abi::func_pcabi0(miniterrno) as unsafe::Pointer, (&libc_errno) as unsafe::Pointer)
    num_cpu_startup = get_cpu_count()
    if phys_page_size_inner == 0 {
        phys_page_size_inner = get_page_size()
    }
}

extern function tstart_sysvicall(newm: &M_inner) -> uint32

// May run with m.p==nil, so write barriers are not allowed.
//x:nowritebarrier
function newosproc(mutable mp: &M_inner) {
    let mutable attr = Pthreadattr {}
    let mutable oset = Sigset {}
    let mutable tid: Pthread = 0
    let mutable ret: int32 = 0
    let mutable size: uint64 = 0
    if pthread_attr_init(&attr) != 0 {
        throw("pthread_attr_init")
    }
    if pthread_attr_setstack(&attr, 0, 0x200000) != 0 {
        throw("pthread_attr_setstack")
    }
    if pthread_attr_getstack(&attr, (&mp.g0.stack.hi) as unsafe::Pointer, &size) != 0 {
        throw("pthread_attr_getstack")
    }
    mp.g0.stack.lo = mp.g0.stack.hi - (size as uintptr)
    if pthread_attr_setdetachstate(&attr, PTHREAD_CREATE_DETACHED) != 0 {
        throw("pthread_attr_setdetachstate")
    }
    sigprocmask(SIG_SETMASK, &sigset_all, &oset)
    ret = retry_on_eagain(function() -> int32 {
        return pthread_create(&tid, &attr, abi::func_pcabi0(tstart_sysvicall), mp as unsafe::Pointer)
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

// Called to initialize a new m (including the bootstrap m).
// Called on the parent thread (main thread in case of bootstrap), can allocate memory.
function mpreinit(mutable mp: &M_inner) {
    mp.gsignal = malg(32 * 1024)
    mp.gsignal.m = mp
}

extern function miniterrno()

// Called to initialize a new m (including the bootstrap m).
// Called on the new thread, cannot allocate memory.
function minit() {
    asmcgocall(abi::func_pcabi0(miniterrno) as unsafe::Pointer, (&libc_errno) as unsafe::Pointer)
    minit_signals()
    getg_inner().m.procid = pthread_self() as uint64
}

// Called from dropm to undo the effect of an minit.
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

//x:nosplit
//x:nowritebarrierrec
function setsig(i: uint32, mutable fn: uintptr) {
    let mutable sa = Sigactiont {}
    sa.sa_flags = SA_SIGINFO | SA_ONSTACK | SA_RESTART
    sa.sa_mask = sigset_all
    if fn == abi::func_pcabi_internal(sighandler) {
        fn = abi::func_pcabi0(sigtramp)
    }
    *((&sa.funcptr) as unsafe::Pointer as &uintptr) = fn
    sigaction(i, &sa, nil)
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
    return *((&sa.funcptr) as unsafe::Pointer as &uintptr)
}

//x:linkname set_signalstack_sp runtime.setSignalstackSP
// set_signalstack_sp sets the ss_sp field of a stackt.
//x:nosplit
function set_signalstack_sp(mutable s: &Stackt, sp: uintptr) {
    *((&s.ss_sp) as unsafe::Pointer as &uintptr) = sp
}

//x:nosplit
//x:nowritebarrierrec
function sigaddset(mutable mask: &Sigset, i: integer) {
    mask.sigbits[(i - 1) / 32] |= 1 << (((i as uint32) - 1) & 31)
}

function sigdelset(mutable mask: &Sigset, i: integer) {
    mask.sigbits[(i - 1) / 32] &= ~(1 << (((i as uint32) - 1) & 31))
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

//x:nosplit
function semacreate(mutable mp: &M_inner) {
    if mp.m_os.waitsema != 0 {
        return
    }
    let mutable sem: &Semt = nil
    mp.m_os.libcall.fn = (&libc_malloc) as unsafe::Pointer as uintptr
    mp.m_os.libcall.n = 1
    mp.m_os.scratch = Mscratch {}
    mp.m_os.scratch.v[0] = unsafe::sizeof(*sem)
    mp.m_os.libcall.args = (&mp.m_os.scratch) as unsafe::Pointer as uintptr
    asmcgocall((&asmsysvicall6x) as unsafe::Pointer, (&mp.m_os.libcall) as unsafe::Pointer)
    sem = mp.m_os.libcall.r1 as unsafe::Pointer as &Semt
    if sem_init(sem, 0, 0) != 0 {
        throw("sem_init")
    }
    mp.m_os.waitsema = sem as unsafe::Pointer as uintptr
}

//x:nosplit
function semasleep(ns: int64) -> int32 {
    let mutable mp = getg_inner().m
    if ns >= 0 {
        mp.m_os.ts.tv_sec = ns / 1000000000
        mp.m_os.ts.tv_nsec = ns % 1000000000
        mp.m_os.libcall.fn = (&libc_sem_reltimedwait_np) as unsafe::Pointer as uintptr
        mp.m_os.libcall.n = 2
        mp.m_os.scratch = Mscratch {}
        mp.m_os.scratch.v[0] = mp.m_os.waitsema
        mp.m_os.scratch.v[1] = (&mp.m_os.ts) as unsafe::Pointer as uintptr
        mp.m_os.libcall.args = (&mp.m_os.scratch) as unsafe::Pointer as uintptr
        asmcgocall((&asmsysvicall6x) as unsafe::Pointer, (&mp.m_os.libcall) as unsafe::Pointer)
        if *mp.m_os.perrno != 0 {
            if *mp.m_os.perrno == ETIMEDOUT or *mp.m_os.perrno == EAGAIN or *mp.m_os.perrno == EINTR {
                return -1
            }
            throw("sem_reltimedwait_np")
        }
        return 0
    }
    loop {
        mp.m_os.libcall.fn = (&libc_sem_wait) as unsafe::Pointer as uintptr
        mp.m_os.libcall.n = 1
        mp.m_os.scratch = Mscratch {}
        mp.m_os.scratch.v[0] = mp.m_os.waitsema
        mp.m_os.libcall.args = (&mp.m_os.scratch) as unsafe::Pointer as uintptr
        asmcgocall((&asmsysvicall6x) as unsafe::Pointer, (&mp.m_os.libcall) as unsafe::Pointer)
        if mp.m_os.libcall.r1 == 0 {
            break
        }
        if *mp.m_os.perrno == EINTR {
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

//x:nosplit
function closefd(fd: int32) -> int32 {
    return sysvicall1(&libc_close, fd as uintptr) as int32
}

//x:nosplit
function exit(r: int32) {
    sysvicall1(&libc_exit, r as uintptr)
}

//x:nosplit
function getcontext(context: &Ucontext) {
    sysvicall1(&libc_getcontext, context as unsafe::Pointer as uintptr)
}

//x:nosplit
function madvise(addr: unsafe::Pointer, n: uintptr, flags: int32) {
    sysvicall3(&libc_madvise, addr as uintptr, n as uintptr, flags as uintptr)
}

//x:linkname mmap_inner runtime.mmap
//x:nosplit
function mmap_inner(addr: unsafe::Pointer, n: uintptr, prot: int32, flags: int32, fd: int32, off: uint32) -> (unsafe::Pointer, integer) {
    let (p, err) = do_mmap(addr as uintptr, n, prot as uintptr, flags as uintptr, fd as uintptr, off as uintptr)
    if p == ~(0 as uintptr) {
        return (nil, err as integer)
    }
    return (p as unsafe::Pointer, 0)
}

//x:linkname do_mmap runtime.doMmap
//x:nosplit
//x:cgo_unsafe_args
function do_mmap(mutable addr: uintptr, n: uintptr, prot: uintptr, flags: uintptr, fd: uintptr, off: uintptr) -> (uintptr, uintptr) {
    let mutable libcall = Libcall {}
    libcall.fn = (&libc_mmap) as unsafe::Pointer as uintptr
    libcall.n = 6
    libcall.args = noescape((&addr) as unsafe::Pointer) as uintptr
    asmcgocall((&asmsysvicall6x) as unsafe::Pointer, (&libcall) as unsafe::Pointer)
    return (libcall.r1, libcall.err)
}

//x:linkname munmap_inner runtime.munmap
//x:nosplit
function munmap_inner(addr: unsafe::Pointer, n: uintptr) {
    sysvicall2(&libc_munmap, addr as uintptr, n as uintptr)
}

const CLOCK_REALTIME = 3

const CLOCK_MONOTONIC = 4

//x:nosplit
function nanotime1() -> int64 {
    let mutable ts = Mts {}
    sysvicall2(&libc_clock_gettime, CLOCK_MONOTONIC, (&ts) as unsafe::Pointer as uintptr)
    return ts.tv_sec * 1e9 + ts.tv_nsec
}

//x:linkname open_inner runtime.open
//x:nosplit
function open_inner(path: &byte, mode: int32, perm: int32) -> int32 {
    return sysvicall3(&libc_open, path as unsafe::Pointer as uintptr, mode as uintptr, perm as uintptr) as int32
}

function pthread_attr_destroy(attr: &Pthreadattr) -> int32 {
    return sysvicall1(&libc_pthread_attr_destroy, attr as unsafe::Pointer as uintptr) as int32
}

function pthread_attr_getstack(attr: &Pthreadattr, addr: unsafe::Pointer, size: &uint64) -> int32 {
    return sysvicall3(&libc_pthread_attr_getstack, attr as unsafe::Pointer as uintptr, addr as uintptr, size as unsafe::Pointer as uintptr) as int32
}

function pthread_attr_init(attr: &Pthreadattr) -> int32 {
    return sysvicall1(&libc_pthread_attr_init, attr as unsafe::Pointer as uintptr) as int32
}

function pthread_attr_setdetachstate(attr: &Pthreadattr, state: int32) -> int32 {
    return sysvicall2(&libc_pthread_attr_setdetachstate, attr as unsafe::Pointer as uintptr, state as uintptr) as int32
}

function pthread_attr_setstack(attr: &Pthreadattr, addr: uintptr, size: uint64) -> int32 {
    return sysvicall3(&libc_pthread_attr_setstack, attr as unsafe::Pointer as uintptr, addr as uintptr, size as uintptr) as int32
}

function pthread_create(thread: &Pthread, attr: &Pthreadattr, fn: uintptr, arg: unsafe::Pointer) -> int32 {
    return sysvicall4(&libc_pthread_create, thread as unsafe::Pointer as uintptr, attr as unsafe::Pointer as uintptr, fn as uintptr, arg as uintptr) as int32
}

function pthread_self() -> Pthread {
    return sysvicall0(&libc_pthread_self) as Pthread
}

//x:linkname signal_m runtime.signalM
function signal_m(mp: &M_inner, sig: integer) {
    sysvicall2(&libc_pthread_kill, mp.procid as Pthread as uintptr, sig as uintptr)
}

//x:nosplit
//x:nowritebarrierrec
function raise(sig: uint32) {
    sysvicall1(&libc_raise, sig as uintptr)
}

function raiseproc(sig: uint32) {
    let pid = sysvicall0(&libc_getpid)
    sysvicall2(&libc_kill, pid, sig as uintptr)
}

//x:linkname read_inner runtime.read
//x:nosplit
function read_inner(fd: int32, buf: unsafe::Pointer, nbyte: int32) -> int32 {
    let (r1, err) = sysvicall3_err(&libc_read, fd as uintptr, buf as uintptr, nbyte as uintptr)
    {
        let c = r1 as int32
        if c >= 0 {
            return c
        }
    }
    return -(err as int32)
}

//x:nosplit
function sem_init(sem: &Semt, pshared: int32, value: uint32) -> int32 {
    return sysvicall3(&libc_sem_init, sem as unsafe::Pointer as uintptr, pshared as uintptr, value as uintptr) as int32
}

//x:nosplit
function sem_post(sem: &Semt) -> int32 {
    return sysvicall1(&libc_sem_post, sem as unsafe::Pointer as uintptr) as int32
}

//x:nosplit
function sem_reltimedwait_np(sem: &Semt, timeout: &Timespec) -> int32 {
    return sysvicall2(&libc_sem_reltimedwait_np, sem as unsafe::Pointer as uintptr, timeout as unsafe::Pointer as uintptr) as int32
}

//x:nosplit
function sem_wait(sem: &Semt) -> int32 {
    return sysvicall1(&libc_sem_wait, sem as unsafe::Pointer as uintptr) as int32
}

function setitimer(which: int32, value: &Itimerval, ovalue: &Itimerval) {
    sysvicall3(&libc_setitimer, which as uintptr, value as unsafe::Pointer as uintptr, ovalue as unsafe::Pointer as uintptr)
}

//x:nosplit
//x:nowritebarrierrec
function sigaction(sig: uint32, act: &Sigactiont, oact: &Sigactiont) {
    sysvicall3(&libc_sigaction, sig as uintptr, act as unsafe::Pointer as uintptr, oact as unsafe::Pointer as uintptr)
}

//x:nosplit
//x:nowritebarrierrec
function sigaltstack(ss: &Stackt, oss: &Stackt) {
    sysvicall2(&libc_sigaltstack, ss as unsafe::Pointer as uintptr, oss as unsafe::Pointer as uintptr)
}

//x:nosplit
//x:nowritebarrierrec
function sigprocmask(how: int32, set: &Sigset, oset: &Sigset) {
    sysvicall3(&libc_sigprocmask, how as uintptr, set as unsafe::Pointer as uintptr, oset as unsafe::Pointer as uintptr)
}

function sysconf(name: int32) -> int64 {
    return sysvicall1(&libc_sysconf, name as uintptr) as int64
}

extern function usleep1(usec: uint32)

//x:nosplit
function usleep_no_g(µs: uint32) {
    usleep1(µs)
}

//x:linkname usleep_inner runtime.usleep
//x:nosplit
function usleep_inner(µs: uint32) {
    usleep1(µs)
}

function walltime() -> (int64, int32) {
    let mutable ts = Mts {}
    sysvicall2(&libc_clock_gettime, CLOCK_REALTIME, (&ts) as unsafe::Pointer as uintptr)
    return (ts.tv_sec, ts.tv_nsec as int32)
}

//x:nosplit
function write1(fd: uintptr, buf: unsafe::Pointer, nbyte: int32) -> int32 {
    let (r1, err) = sysvicall3_err(&libc_write, fd, buf as uintptr, nbyte as uintptr)
    {
        let c = r1 as int32
        if c >= 0 {
            return c
        }
    }
    return -(err as int32)
}

//x:nosplit
function pipe2(flags: int32) -> (int32, int32, int32) {
    let mutable p: [int32; 2] = ([int32; 2])::zero()
    let (_, e) = sysvicall2_err(&libc_pipe2, noescape((&p) as unsafe::Pointer) as uintptr, flags as uintptr)
    return (p[0], p[1], e as int32)
}

//x:nosplit
function fcntl_inner(fd: int32, cmd: int32, arg: int32) -> (int32, int32) {
    let (r1, err) = sysvicall3_err(&libc_fcntl, fd as uintptr, cmd as uintptr, arg as uintptr)
    return (r1 as int32, err as int32)
}

extern function osyield1()

//x:nosplit
function osyield_no_g() {
    osyield1()
}

//x:nosplit
function osyield() {
    sysvicall0(&libc_sched_yield)
}

//x:linkname executable_path os.executablePath
let mutable executable_path: string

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

const AT_SUN_EXECNAME = 2014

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
                AT_SUN_EXECNAME => {
                    executable_path = gostringnocopy(val as unsafe::Pointer as &byte)
                }
            }
            i += 2
        }
    }
    return i / 2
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

//x:cgo_export_dynamic runtime.end _end
//x:cgo_export_dynamic runtime.etext _etext
//x:cgo_export_dynamic runtime.edata _edata
//x:cgo_import_dynamic libc____errno ___errno "libc.so"
//x:cgo_import_dynamic libc_clock_gettime clock_gettime "libc.so"
//x:cgo_import_dynamic libc_exit _exit "libc.so"
//x:cgo_import_dynamic libc_getcontext getcontext "libc.so"
//x:cgo_import_dynamic libc_kill kill "libc.so"
//x:cgo_import_dynamic libc_madvise madvise "libc.so"
//x:cgo_import_dynamic libc_malloc malloc "libc.so"
//x:cgo_import_dynamic libc_mmap mmap "libc.so"
//x:cgo_import_dynamic libc_munmap munmap "libc.so"
//x:cgo_import_dynamic libc_open open "libc.so"
//x:cgo_import_dynamic libc_pthread_attr_destroy pthread_attr_destroy "libc.so"
//x:cgo_import_dynamic libc_pthread_attr_getstack pthread_attr_getstack "libc.so"
//x:cgo_import_dynamic libc_pthread_attr_init pthread_attr_init "libc.so"
//x:cgo_import_dynamic libc_pthread_attr_setdetachstate pthread_attr_setdetachstate "libc.so"
//x:cgo_import_dynamic libc_pthread_attr_setstack pthread_attr_setstack "libc.so"
//x:cgo_import_dynamic libc_pthread_create pthread_create "libc.so"
//x:cgo_import_dynamic libc_pthread_self pthread_self "libc.so"
//x:cgo_import_dynamic libc_pthread_kill pthread_kill "libc.so"
//x:cgo_import_dynamic libc_raise raise "libc.so"
//x:cgo_import_dynamic libc_read read "libc.so"
//x:cgo_import_dynamic libc_select select "libc.so"
//x:cgo_import_dynamic libc_sched_yield sched_yield "libc.so"
//x:cgo_import_dynamic libc_sem_init sem_init "libc.so"
//x:cgo_import_dynamic libc_sem_post sem_post "libc.so"
//x:cgo_import_dynamic libc_sem_reltimedwait_np sem_reltimedwait_np "libc.so"
//x:cgo_import_dynamic libc_sem_wait sem_wait "libc.so"
//x:cgo_import_dynamic libc_setitimer setitimer "libc.so"
//x:cgo_import_dynamic libc_sigaction sigaction "libc.so"
//x:cgo_import_dynamic libc_sigaltstack sigaltstack "libc.so"
//x:cgo_import_dynamic libc_sigprocmask sigprocmask "libc.so"
//x:cgo_import_dynamic libc_sysconf sysconf "libc.so"
//x:cgo_import_dynamic libc_usleep usleep "libc.so"
//x:cgo_import_dynamic libc_write write "libc.so"
//x:cgo_import_dynamic libc_pipe2 pipe2 "libc.so"
//x:linkname libc_errno libc____errno
//x:linkname libc_clock_gettime libc_clock_gettime
//x:linkname libc_exit libc_exit
//x:linkname libc_getcontext libc_getcontext
//x:linkname libc_kill libc_kill
//x:linkname libc_madvise libc_madvise
//x:linkname libc_malloc libc_malloc
//x:linkname libc_mmap libc_mmap
//x:linkname libc_munmap libc_munmap
//x:linkname libc_open libc_open
//x:linkname libc_pthread_attr_destroy libc_pthread_attr_destroy
//x:linkname libc_pthread_attr_getstack libc_pthread_attr_getstack
//x:linkname libc_pthread_attr_init libc_pthread_attr_init
//x:linkname libc_pthread_attr_setdetachstate libc_pthread_attr_setdetachstate
//x:linkname libc_pthread_attr_setstack libc_pthread_attr_setstack
//x:linkname libc_pthread_create libc_pthread_create
//x:linkname libc_pthread_self libc_pthread_self
//x:linkname libc_pthread_kill libc_pthread_kill
//x:linkname libc_raise libc_raise
//x:linkname libc_read libc_read
//x:linkname libc_select libc_select
//x:linkname libc_sched_yield libc_sched_yield
//x:linkname libc_sem_init libc_sem_init
//x:linkname libc_sem_post libc_sem_post
//x:linkname libc_sem_reltimedwait_np libc_sem_reltimedwait_np
//x:linkname libc_sem_wait libc_sem_wait
//x:linkname libc_setitimer libc_setitimer
//x:linkname libc_sigaction libc_sigaction
//x:linkname libc_sigaltstack libc_sigaltstack
//x:linkname libc_sigprocmask libc_sigprocmask
//x:linkname libc_sysconf libc_sysconf
//x:linkname libc_usleep libc_usleep
//x:linkname libc_write libc_write
//x:linkname libc_pipe2 libc_pipe2
