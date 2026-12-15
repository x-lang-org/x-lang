// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file contains main runtime AIX syscalls.
// Pollset syscalls are in netpoll_aix.go.
// The implementation is based on Solaris and Windows.
// Each syscall is made by calling its libc symbol using asmcgocall and asmsyscall6
// assembly functions.

// X 0.0.1 — src/runtime/os2_aix.x
module runtime

import internal.runtime.sys
import unsafe

let mutable libc_n_pthreads: LibFunc

let mutable libc_mod_init: LibFunc

// libc
let mutable libc_errno: LibFunc

let mutable libc_clock_gettime: LibFunc

let mutable libc_close: LibFunc

let mutable libc_exit: LibFunc

let mutable libc_getpid: LibFunc

let mutable libc_getsystemcfg: LibFunc

let mutable libc_kill: LibFunc

let mutable libc_madvise: LibFunc

let mutable libc_malloc: LibFunc

let mutable libc_mmap: LibFunc

let mutable libc_mprotect: LibFunc

let mutable libc_munmap: LibFunc

let mutable libc_open: LibFunc

let mutable libc_pipe: LibFunc

let mutable libc_raise: LibFunc

let mutable libc_read: LibFunc

let mutable libc_sched_yield: LibFunc

let mutable libc_sem_init: LibFunc

let mutable libc_sem_post: LibFunc

let mutable libc_sem_timedwait: LibFunc

let mutable libc_sem_wait: LibFunc

let mutable libc_setitimer: LibFunc

let mutable libc_sigaction: LibFunc

let mutable libc_sigaltstack: LibFunc

let mutable libc_sysconf: LibFunc

let mutable libc_usleep: LibFunc

let mutable libc_write: LibFunc

let mutable libc_getuid: LibFunc

let mutable libc_geteuid: LibFunc

let mutable libc_getgid: LibFunc

let mutable libc_getegid: LibFunc

let mutable libpthread_pth_init: LibFunc

let mutable libpthread_attr_destroy: LibFunc

let mutable libpthread_attr_init: LibFunc

let mutable libpthread_attr_getstacksize: LibFunc

let mutable libpthread_attr_setstacksize: LibFunc

let mutable libpthread_attr_setdetachstate: LibFunc

let mutable libpthread_attr_setstackaddr: LibFunc

let mutable libpthread_create: LibFunc

let mutable libpthread_sigthreadmask: LibFunc

let mutable libpthread_self: LibFunc

let mutable libpthread_kill: LibFunc

type LibFunc = uintptr

// asmsyscall6 calls the libc symbol using a C convention.
// It's defined in sys_aix_ppc64.go.
let mutable asmsyscall6: LibFunc

//x:nowritebarrier
//x:nosplit
function syscall0(mutable fn: &LibFunc) -> (uintptr, uintptr) {
    let gp = getg_inner()
    let mutable mp = gp.m
    let mutable reset_libcall = true
    if mp.libcallsp == 0 {
        mp.libcallg.set(gp)
        mp.libcallpc = sys::get_caller_pc()
        mp.libcallsp = sys::get_caller_sp()
    } else {
        reset_libcall = false
    }
    let mutable c = Libcall { fn: fn as unsafe::Pointer as uintptr, n: 0, args: (&fn) as unsafe::Pointer as uintptr }
    asmcgocall((&asmsyscall6) as unsafe::Pointer, (&c) as unsafe::Pointer)
    if reset_libcall {
        mp.libcallsp = 0
    }
    return (c.r1, c.err)
}

//x:nowritebarrier
//x:nosplit
function syscall1(fn: &LibFunc, mutable a0: uintptr) -> (uintptr, uintptr) {
    let gp = getg_inner()
    let mutable mp = gp.m
    let mutable reset_libcall = true
    if mp.libcallsp == 0 {
        mp.libcallg.set(gp)
        mp.libcallpc = sys::get_caller_pc()
        mp.libcallsp = sys::get_caller_sp()
    } else {
        reset_libcall = false
    }
    let mutable c = Libcall { fn: fn as unsafe::Pointer as uintptr, n: 1, args: (&a0) as unsafe::Pointer as uintptr }
    asmcgocall((&asmsyscall6) as unsafe::Pointer, (&c) as unsafe::Pointer)
    if reset_libcall {
        mp.libcallsp = 0
    }
    return (c.r1, c.err)
}

//x:nowritebarrier
//x:nosplit
//x:cgo_unsafe_args
function syscall2(fn: &LibFunc, mutable a0: uintptr, a1: uintptr) -> (uintptr, uintptr) {
    let gp = getg_inner()
    let mutable mp = gp.m
    let mutable reset_libcall = true
    if mp.libcallsp == 0 {
        mp.libcallg.set(gp)
        mp.libcallpc = sys::get_caller_pc()
        mp.libcallsp = sys::get_caller_sp()
    } else {
        reset_libcall = false
    }
    let mutable c = Libcall { fn: fn as unsafe::Pointer as uintptr, n: 2, args: (&a0) as unsafe::Pointer as uintptr }
    asmcgocall((&asmsyscall6) as unsafe::Pointer, (&c) as unsafe::Pointer)
    if reset_libcall {
        mp.libcallsp = 0
    }
    return (c.r1, c.err)
}

//x:nowritebarrier
//x:nosplit
//x:cgo_unsafe_args
function syscall3(fn: &LibFunc, mutable a0: uintptr, a1: uintptr, a2: uintptr) -> (uintptr, uintptr) {
    let gp = getg_inner()
    let mutable mp = gp.m
    let mutable reset_libcall = true
    if mp.libcallsp == 0 {
        mp.libcallg.set(gp)
        mp.libcallpc = sys::get_caller_pc()
        mp.libcallsp = sys::get_caller_sp()
    } else {
        reset_libcall = false
    }
    let mutable c = Libcall { fn: fn as unsafe::Pointer as uintptr, n: 3, args: (&a0) as unsafe::Pointer as uintptr }
    asmcgocall((&asmsyscall6) as unsafe::Pointer, (&c) as unsafe::Pointer)
    if reset_libcall {
        mp.libcallsp = 0
    }
    return (c.r1, c.err)
}

//x:nowritebarrier
//x:nosplit
//x:cgo_unsafe_args
function syscall4(fn: &LibFunc, mutable a0: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr) {
    let gp = getg_inner()
    let mutable mp = gp.m
    let mutable reset_libcall = true
    if mp.libcallsp == 0 {
        mp.libcallg.set(gp)
        mp.libcallpc = sys::get_caller_pc()
        mp.libcallsp = sys::get_caller_sp()
    } else {
        reset_libcall = false
    }
    let mutable c = Libcall { fn: fn as unsafe::Pointer as uintptr, n: 4, args: (&a0) as unsafe::Pointer as uintptr }
    asmcgocall((&asmsyscall6) as unsafe::Pointer, (&c) as unsafe::Pointer)
    if reset_libcall {
        mp.libcallsp = 0
    }
    return (c.r1, c.err)
}

//x:nowritebarrier
//x:nosplit
//x:cgo_unsafe_args
function syscall5(fn: &LibFunc, mutable a0: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr) -> (uintptr, uintptr) {
    let gp = getg_inner()
    let mutable mp = gp.m
    let mutable reset_libcall = true
    if mp.libcallsp == 0 {
        mp.libcallg.set(gp)
        mp.libcallpc = sys::get_caller_pc()
        mp.libcallsp = sys::get_caller_sp()
    } else {
        reset_libcall = false
    }
    let mutable c = Libcall { fn: fn as unsafe::Pointer as uintptr, n: 5, args: (&a0) as unsafe::Pointer as uintptr }
    asmcgocall((&asmsyscall6) as unsafe::Pointer, (&c) as unsafe::Pointer)
    if reset_libcall {
        mp.libcallsp = 0
    }
    return (c.r1, c.err)
}

//x:nowritebarrier
//x:nosplit
//x:cgo_unsafe_args
function syscall6(fn: &LibFunc, mutable a0: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr) -> (uintptr, uintptr) {
    let gp = getg_inner()
    let mutable mp = gp.m
    let mutable reset_libcall = true
    if mp.libcallsp == 0 {
        mp.libcallg.set(gp)
        mp.libcallpc = sys::get_caller_pc()
        mp.libcallsp = sys::get_caller_sp()
    } else {
        reset_libcall = false
    }
    let mutable c = Libcall { fn: fn as unsafe::Pointer as uintptr, n: 6, args: (&a0) as unsafe::Pointer as uintptr }
    asmcgocall((&asmsyscall6) as unsafe::Pointer, (&c) as unsafe::Pointer)
    if reset_libcall {
        mp.libcallsp = 0
    }
    return (c.r1, c.err)
}

extern function exit1(code: int32)

//x:nosplit
function exit(code: int32) {
    let gp = getg_inner()
    if gp != nil {
        syscall1(&libc_exit, code as uintptr)
        return
    }
    exit1(code)
}

extern function write2(fd: uintptr, p: uintptr, n: int32) -> int32

//x:nosplit
function write1(fd: uintptr, p: unsafe::Pointer, n: int32) -> int32 {
    let gp = getg_inner()
    if gp != nil {
        let (r, errno) = syscall3(&libc_write, fd as uintptr, p as uintptr, n as uintptr)
        if r as int32 < 0 {
            return -(errno as int32)
        }
        return r as int32
    }
    return write2(fd, p as uintptr, n)
}

//x:linkname read_inner runtime.read
//x:nosplit
function read_inner(fd: int32, p: unsafe::Pointer, n: int32) -> int32 {
    let (r, errno) = syscall3(&libc_read, fd as uintptr, p as uintptr, n as uintptr)
    if r as int32 < 0 {
        return -(errno as int32)
    }
    return r as int32
}

//x:linkname open_inner runtime.open
//x:nosplit
function open_inner(name: &byte, mode: int32, perm: int32) -> int32 {
    let (r, _) = syscall3(&libc_open, name as unsafe::Pointer as uintptr, mode as uintptr, perm as uintptr)
    return r as int32
}

//x:nosplit
function closefd(fd: int32) -> int32 {
    let (r, _) = syscall1(&libc_close, fd as uintptr)
    return r as int32
}

//x:linkname pipe_inner runtime.pipe
//x:nosplit
function pipe_inner() -> (int32, int32, int32) {
    let mutable p: [int32; 2] = ([int32; 2])::zero()
    let (_, err) = syscall1(&libc_pipe, noescape((&p[0]) as unsafe::Pointer) as uintptr)
    return (p[0], p[1], err as int32)
}

//x:linkname mmap_inner runtime.mmap
// mmap_inner calls the mmap system call.
// We only pass the lower 32 bits of file offset to the
// assembly routine; the higher bits (if required), should be provided
// by the assembly routine as 0.
// The err result is an OS error code such as ENOMEM.
//x:nosplit
function mmap_inner(addr: unsafe::Pointer, n: uintptr, prot: int32, flags: int32, fd: int32, off: uint32) -> (unsafe::Pointer, integer) {
    let (r, err0) = syscall6(&libc_mmap, addr as uintptr, n as uintptr, prot as uintptr, flags as uintptr, fd as uintptr, off as uintptr)
    if r == ~(0 as uintptr) {
        return (nil, err0 as integer)
    }
    return (r as unsafe::Pointer, err0 as integer)
}

//x:nosplit
function mprotect(addr: unsafe::Pointer, n: uintptr, prot: int32) -> (unsafe::Pointer, integer) {
    let (r, err0) = syscall3(&libc_mprotect, addr as uintptr, n as uintptr, prot as uintptr)
    if r == ~(0 as uintptr) {
        return (nil, err0 as integer)
    }
    return (r as unsafe::Pointer, err0 as integer)
}

//x:linkname munmap_inner runtime.munmap
//x:nosplit
function munmap_inner(addr: unsafe::Pointer, n: uintptr) {
    let (r, err) = syscall2(&libc_munmap, addr as uintptr, n as uintptr)
    if r as int32 == -1 {
        println("syscall munmap failed: ", err as Hex)
        throw("syscall munmap")
    }
}

//x:nosplit
function madvise(addr: unsafe::Pointer, n: uintptr, flags: int32) {
    let (r, err) = syscall3(&libc_madvise, addr as uintptr, n as uintptr, flags as uintptr)
    if r as int32 == -1 {
        println("syscall madvise failed: ", err as Hex)
        throw("syscall madvise")
    }
}

extern function sigaction1(sig: uintptr, new: uintptr, old: uintptr)

//x:nosplit
function sigaction(sig: uintptr, new: &Sigactiont, old: &Sigactiont) {
    let gp = getg_inner()
    if gp != nil {
        let (r, err) = syscall3(&libc_sigaction, sig, new as unsafe::Pointer as uintptr, old as unsafe::Pointer as uintptr)
        if r as int32 == -1 {
            println("Sigaction failed for sig: ", sig, " with error:", err as Hex)
            throw("syscall sigaction")
        }
        return
    }
    sigaction1(sig, new as unsafe::Pointer as uintptr, old as unsafe::Pointer as uintptr)
}

//x:nosplit
function sigaltstack(new: &Stackt, old: &Stackt) {
    let (r, err) = syscall2(&libc_sigaltstack, new as unsafe::Pointer as uintptr, old as unsafe::Pointer as uintptr)
    if r as int32 == -1 {
        println("syscall sigaltstack failed: ", err as Hex)
        throw("syscall sigaltstack")
    }
}

//x:nosplit
//x:linkname internal_cpu_getsystemcfg internal/cpu.getsystemcfg
function internal_cpu_getsystemcfg(label: uint) -> uint {
    let (r, _) = syscall1(&libc_getsystemcfg, label as uintptr)
    return r as uint
}

extern function usleep1(us: uint32)

//x:nosplit
function usleep_no_g(us: uint32) {
    usleep1(us)
}

//x:linkname usleep_inner runtime.usleep
//x:nosplit
function usleep_inner(us: uint32) {
    let (r, err) = syscall1(&libc_usleep, us as uintptr)
    if r as int32 == -1 {
        println("syscall usleep failed: ", err as Hex)
        throw("syscall usleep")
    }
}

//x:nosplit
function clock_gettime(clockid: int32, tp: &Timespec) -> int32 {
    let (r, _) = syscall2(&libc_clock_gettime, clockid as uintptr, tp as unsafe::Pointer as uintptr)
    return r as int32
}

//x:nosplit
function setitimer(mode: int32, new: &Itimerval, old: &Itimerval) {
    let (r, err) = syscall3(&libc_setitimer, mode as uintptr, new as unsafe::Pointer as uintptr, old as unsafe::Pointer as uintptr)
    if r as int32 == -1 {
        println("syscall setitimer failed: ", err as Hex)
        throw("syscall setitimer")
    }
}

//x:nosplit
function malloc(size: uintptr) -> unsafe::Pointer {
    let (r, _) = syscall1(&libc_malloc, size)
    return r as unsafe::Pointer
}

//x:nosplit
function sem_init(sem: &Semt, pshared: int32, value: uint32) -> int32 {
    let (r, _) = syscall3(&libc_sem_init, sem as unsafe::Pointer as uintptr, pshared as uintptr, value as uintptr)
    return r as int32
}

//x:nosplit
function sem_wait(sem: &Semt) -> (int32, int32) {
    let (r, err) = syscall1(&libc_sem_wait, sem as unsafe::Pointer as uintptr)
    return (r as int32, err as int32)
}

//x:nosplit
function sem_post(sem: &Semt) -> int32 {
    let (r, _) = syscall1(&libc_sem_post, sem as unsafe::Pointer as uintptr)
    return r as int32
}

//x:nosplit
function sem_timedwait(sem: &Semt, timeout: &Timespec) -> (int32, int32) {
    let (r, err) = syscall2(&libc_sem_timedwait, sem as unsafe::Pointer as uintptr, timeout as unsafe::Pointer as uintptr)
    return (r as int32, err as int32)
}

//x:nosplit
function raise(sig: uint32) {
    let (r, err) = syscall1(&libc_raise, sig as uintptr)
    if r as int32 == -1 {
        println("syscall raise failed: ", err as Hex)
        throw("syscall raise")
    }
}

//x:nosplit
function raiseproc(sig: uint32) {
    let (pid, err) = syscall0(&libc_getpid)
    if pid as int32 == -1 {
        println("syscall getpid failed: ", err as Hex)
        throw("syscall raiseproc")
    }
    syscall2(&libc_kill, pid, sig as uintptr)
}

extern function osyield1()

//x:nosplit
function osyield_no_g() {
    osyield1()
}

//x:nosplit
function osyield() {
    let (r, err) = syscall0(&libc_sched_yield)
    if r as int32 == -1 {
        println("syscall osyield failed: ", err as Hex)
        throw("syscall osyield")
    }
}

//x:nosplit
function sysconf(name: int32) -> uintptr {
    let (r, _) = syscall1(&libc_sysconf, name as uintptr)
    if r as int32 == -1 {
        throw("syscall sysconf")
    }
    return r
}

//x:nosplit
function pthread_attr_destroy(attr: &Pthread_attr) -> int32 {
    let (r, _) = syscall1(&libpthread_attr_destroy, attr as unsafe::Pointer as uintptr)
    return r as int32
}

extern function pthread_attr_init1(attr: uintptr) -> int32

//x:nosplit
function pthread_attr_init(attr: &Pthread_attr) -> int32 {
    let gp = getg_inner()
    if gp != nil {
        let (r, _) = syscall1(&libpthread_attr_init, attr as unsafe::Pointer as uintptr)
        return r as int32
    }
    return pthread_attr_init1(attr as unsafe::Pointer as uintptr)
}

extern function pthread_attr_setdetachstate1(attr: uintptr, state: int32) -> int32

//x:nosplit
function pthread_attr_setdetachstate(attr: &Pthread_attr, state: int32) -> int32 {
    let gp = getg_inner()
    if gp != nil {
        let (r, _) = syscall2(&libpthread_attr_setdetachstate, attr as unsafe::Pointer as uintptr, state as uintptr)
        return r as int32
    }
    return pthread_attr_setdetachstate1(attr as unsafe::Pointer as uintptr, state)
}

//x:nosplit
function pthread_attr_setstackaddr(attr: &Pthread_attr, stk: unsafe::Pointer) -> int32 {
    let (r, _) = syscall2(&libpthread_attr_setstackaddr, attr as unsafe::Pointer as uintptr, stk as uintptr)
    return r as int32
}

//x:nosplit
function pthread_attr_getstacksize(attr: &Pthread_attr, size: &uint64) -> int32 {
    let (r, _) = syscall2(&libpthread_attr_getstacksize, attr as unsafe::Pointer as uintptr, size as unsafe::Pointer as uintptr)
    return r as int32
}

extern function pthread_attr_setstacksize1(attr: uintptr, size: uint64) -> int32

//x:nosplit
function pthread_attr_setstacksize(attr: &Pthread_attr, size: uint64) -> int32 {
    let gp = getg_inner()
    if gp != nil {
        let (r, _) = syscall2(&libpthread_attr_setstacksize, attr as unsafe::Pointer as uintptr, size as uintptr)
        return r as int32
    }
    return pthread_attr_setstacksize1(attr as unsafe::Pointer as uintptr, size)
}

extern function pthread_create1(tid: uintptr, attr: uintptr, fn: uintptr, arg: uintptr) -> int32

//x:nosplit
function pthread_create(tid: &Pthread, attr: &Pthread_attr, fn: unsafe::Pointer, arg: unsafe::Pointer) -> int32 {
    let gp = getg_inner()
    if gp != nil {
        let (r, _) = syscall4(&libpthread_create, tid as unsafe::Pointer as uintptr, attr as unsafe::Pointer as uintptr, fn as uintptr, arg as uintptr)
        return r as int32
    }
    return pthread_create1(tid as unsafe::Pointer as uintptr, attr as unsafe::Pointer as uintptr, fn as uintptr, arg as uintptr)
}

// On multi-thread program, sigprocmask must not be called.
// It's replaced by sigthreadmask.
extern function sigprocmask1(how: uintptr, new: uintptr, old: uintptr)

//x:nosplit
function sigprocmask(how: int32, new: &Sigset, old: &Sigset) {
    let gp = getg_inner()
    if gp != nil and gp.m != nil {
        let (r, err) = syscall3(&libpthread_sigthreadmask, how as uintptr, new as unsafe::Pointer as uintptr, old as unsafe::Pointer as uintptr)
        if r as int32 != 0 {
            println("syscall sigthreadmask failed: ", err as Hex)
            throw("syscall sigthreadmask")
        }
        return
    }
    sigprocmask1(how as uintptr, new as unsafe::Pointer as uintptr, old as unsafe::Pointer as uintptr)
}

//x:nosplit
function pthread_self() -> Pthread {
    let (r, _) = syscall0(&libpthread_self)
    return r as Pthread
}

//x:linkname signal_m runtime.signalM
//x:nosplit
function signal_m(mp: &M_inner, sig: integer) {
    syscall2(&libpthread_kill, mp.procid as Pthread as uintptr, sig as uintptr)
}

//x:cgo_import_dynamic libc___n_pthreads __n_pthreads "libpthread.a/shr_xpg5_64.o"
//x:cgo_import_dynamic libc___mod_init __mod_init "libc.a/shr_64.o"
//x:linkname libc_n_pthreads libc___n_pthreads
//x:linkname libc_mod_init libc___mod_init
//x:cgo_import_dynamic libc__Errno _Errno "libc.a/shr_64.o"
//x:cgo_import_dynamic libc_clock_gettime clock_gettime "libc.a/shr_64.o"
//x:cgo_import_dynamic libc_close close "libc.a/shr_64.o"
//x:cgo_import_dynamic libc_exit _exit "libc.a/shr_64.o"
//x:cgo_import_dynamic libc_getpid getpid "libc.a/shr_64.o"
//x:cgo_import_dynamic libc_getsystemcfg getsystemcfg "libc.a/shr_64.o"
//x:cgo_import_dynamic libc_kill kill "libc.a/shr_64.o"
//x:cgo_import_dynamic libc_madvise madvise "libc.a/shr_64.o"
//x:cgo_import_dynamic libc_malloc malloc "libc.a/shr_64.o"
//x:cgo_import_dynamic libc_mmap mmap "libc.a/shr_64.o"
//x:cgo_import_dynamic libc_mprotect mprotect "libc.a/shr_64.o"
//x:cgo_import_dynamic libc_munmap munmap "libc.a/shr_64.o"
//x:cgo_import_dynamic libc_open open "libc.a/shr_64.o"
//x:cgo_import_dynamic libc_pipe pipe "libc.a/shr_64.o"
//x:cgo_import_dynamic libc_raise raise "libc.a/shr_64.o"
//x:cgo_import_dynamic libc_read read "libc.a/shr_64.o"
//x:cgo_import_dynamic libc_sched_yield sched_yield "libc.a/shr_64.o"
//x:cgo_import_dynamic libc_sem_init sem_init "libc.a/shr_64.o"
//x:cgo_import_dynamic libc_sem_post sem_post "libc.a/shr_64.o"
//x:cgo_import_dynamic libc_sem_timedwait sem_timedwait "libc.a/shr_64.o"
//x:cgo_import_dynamic libc_sem_wait sem_wait "libc.a/shr_64.o"
//x:cgo_import_dynamic libc_setitimer setitimer "libc.a/shr_64.o"
//x:cgo_import_dynamic libc_sigaction sigaction "libc.a/shr_64.o"
//x:cgo_import_dynamic libc_sigaltstack sigaltstack "libc.a/shr_64.o"
//x:cgo_import_dynamic libc_sysconf sysconf "libc.a/shr_64.o"
//x:cgo_import_dynamic libc_usleep usleep "libc.a/shr_64.o"
//x:cgo_import_dynamic libc_write write "libc.a/shr_64.o"
//x:cgo_import_dynamic libc_getuid getuid "libc.a/shr_64.o"
//x:cgo_import_dynamic libc_geteuid geteuid "libc.a/shr_64.o"
//x:cgo_import_dynamic libc_getgid getgid "libc.a/shr_64.o"
//x:cgo_import_dynamic libc_getegid getegid "libc.a/shr_64.o"
//x:cgo_import_dynamic libpthread___pth_init __pth_init "libpthread.a/shr_xpg5_64.o"
//x:cgo_import_dynamic libpthread_attr_destroy pthread_attr_destroy "libpthread.a/shr_xpg5_64.o"
//x:cgo_import_dynamic libpthread_attr_init pthread_attr_init "libpthread.a/shr_xpg5_64.o"
//x:cgo_import_dynamic libpthread_attr_getstacksize pthread_attr_getstacksize "libpthread.a/shr_xpg5_64.o"
//x:cgo_import_dynamic libpthread_attr_setstacksize pthread_attr_setstacksize "libpthread.a/shr_xpg5_64.o"
//x:cgo_import_dynamic libpthread_attr_setdetachstate pthread_attr_setdetachstate "libpthread.a/shr_xpg5_64.o"
//x:cgo_import_dynamic libpthread_attr_setstackaddr pthread_attr_setstackaddr "libpthread.a/shr_xpg5_64.o"
//x:cgo_import_dynamic libpthread_create pthread_create "libpthread.a/shr_xpg5_64.o"
//x:cgo_import_dynamic libpthread_sigthreadmask sigthreadmask "libpthread.a/shr_xpg5_64.o"
//x:cgo_import_dynamic libpthread_self pthread_self "libpthread.a/shr_xpg5_64.o"
//x:cgo_import_dynamic libpthread_kill pthread_kill "libpthread.a/shr_xpg5_64.o"
//x:linkname libc_errno libc__Errno
//x:linkname libc_clock_gettime libc_clock_gettime
//x:linkname libc_close libc_close
//x:linkname libc_exit libc_exit
//x:linkname libc_getpid libc_getpid
//x:linkname libc_getsystemcfg libc_getsystemcfg
//x:linkname libc_kill libc_kill
//x:linkname libc_madvise libc_madvise
//x:linkname libc_malloc libc_malloc
//x:linkname libc_mmap libc_mmap
//x:linkname libc_mprotect libc_mprotect
//x:linkname libc_munmap libc_munmap
//x:linkname libc_open libc_open
//x:linkname libc_pipe libc_pipe
//x:linkname libc_raise libc_raise
//x:linkname libc_read libc_read
//x:linkname libc_sched_yield libc_sched_yield
//x:linkname libc_sem_init libc_sem_init
//x:linkname libc_sem_post libc_sem_post
//x:linkname libc_sem_timedwait libc_sem_timedwait
//x:linkname libc_sem_wait libc_sem_wait
//x:linkname libc_setitimer libc_setitimer
//x:linkname libc_sigaction libc_sigaction
//x:linkname libc_sigaltstack libc_sigaltstack
//x:linkname libc_sysconf libc_sysconf
//x:linkname libc_usleep libc_usleep
//x:linkname libc_write libc_write
//x:linkname libc_getuid libc_getuid
//x:linkname libc_geteuid libc_geteuid
//x:linkname libc_getgid libc_getgid
//x:linkname libc_getegid libc_getegid
//x:linkname libpthread_pth_init libpthread___pth_init
//x:linkname libpthread_attr_destroy libpthread_attr_destroy
//x:linkname libpthread_attr_init libpthread_attr_init
//x:linkname libpthread_attr_getstacksize libpthread_attr_getstacksize
//x:linkname libpthread_attr_setstacksize libpthread_attr_setstacksize
//x:linkname libpthread_attr_setdetachstate libpthread_attr_setdetachstate
//x:linkname libpthread_attr_setstackaddr libpthread_attr_setstackaddr
//x:linkname libpthread_create libpthread_create
//x:linkname libpthread_sigthreadmask libpthread_sigthreadmask
//x:linkname libpthread_self libpthread_self
//x:linkname libpthread_kill libpthread_kill
