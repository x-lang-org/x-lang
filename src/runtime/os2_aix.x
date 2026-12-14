// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file contains main runtime AIX syscalls.
// Pollset syscalls are in netpoll_aix.go.
// The implementation is based on Solaris and Windows.
// Each syscall is made by calling its libc symbol using asmcgocall and asmsyscall6
// assembly functions.

// Translated from go1.27.5 src/runtime/os2_aix.go
module runtime

import internal.runtime.sys
import unsafe

let mutable libc_n_pthreads: LibFunc = 0

let mutable libc_mod_init: LibFunc = 0

// libc
let mutable libc_errno: LibFunc = 0

let mutable libc_clock_gettime: LibFunc = 0

let mutable libc_close: LibFunc = 0

let mutable libc_exit: LibFunc = 0

let mutable libc_getpid: LibFunc = 0

let mutable libc_getsystemcfg: LibFunc = 0

let mutable libc_kill: LibFunc = 0

let mutable libc_madvise: LibFunc = 0

let mutable libc_malloc: LibFunc = 0

let mutable libc_mmap: LibFunc = 0

let mutable libc_mprotect: LibFunc = 0

let mutable libc_munmap: LibFunc = 0

let mutable libc_open: LibFunc = 0

let mutable libc_pipe: LibFunc = 0

let mutable libc_raise: LibFunc = 0

let mutable libc_read: LibFunc = 0

let mutable libc_sched_yield: LibFunc = 0

let mutable libc_sem_init: LibFunc = 0

let mutable libc_sem_post: LibFunc = 0

let mutable libc_sem_timedwait: LibFunc = 0

let mutable libc_sem_wait: LibFunc = 0

let mutable libc_setitimer: LibFunc = 0

let mutable libc_sigaction: LibFunc = 0

let mutable libc_sigaltstack: LibFunc = 0

let mutable libc_sysconf: LibFunc = 0

let mutable libc_usleep: LibFunc = 0

let mutable libc_write: LibFunc = 0

let mutable libc_getuid: LibFunc = 0

let mutable libc_geteuid: LibFunc = 0

let mutable libc_getgid: LibFunc = 0

let mutable libc_getegid: LibFunc = 0

let mutable libpthread_pth_init: LibFunc = 0

let mutable libpthread_attr_destroy: LibFunc = 0

let mutable libpthread_attr_init: LibFunc = 0

let mutable libpthread_attr_getstacksize: LibFunc = 0

let mutable libpthread_attr_setstacksize: LibFunc = 0

let mutable libpthread_attr_setdetachstate: LibFunc = 0

let mutable libpthread_attr_setstackaddr: LibFunc = 0

let mutable libpthread_create: LibFunc = 0

let mutable libpthread_sigthreadmask: LibFunc = 0

let mutable libpthread_self: LibFunc = 0

let mutable libpthread_kill: LibFunc = 0

type LibFunc = uintptr

// asmsyscall6 calls the libc symbol using a C convention.
// It's defined in sys_aix_ppc64.go.
let mutable asmsyscall6: LibFunc = 0

//go:nowritebarrier
//go:nosplit
function syscall0(mutable fn: &LibFunc) -> (uintptr, uintptr) {
    let gp = getg()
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

//go:nowritebarrier
//go:nosplit
function syscall1(fn: &LibFunc, mutable a0: uintptr) -> (uintptr, uintptr) {
    let gp = getg()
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

//go:nowritebarrier
//go:nosplit
//go:cgo_unsafe_args
function syscall2(fn: &LibFunc, mutable a0: uintptr, a1: uintptr) -> (uintptr, uintptr) {
    let gp = getg()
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

//go:nowritebarrier
//go:nosplit
//go:cgo_unsafe_args
function syscall3(fn: &LibFunc, mutable a0: uintptr, a1: uintptr, a2: uintptr) -> (uintptr, uintptr) {
    let gp = getg()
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

//go:nowritebarrier
//go:nosplit
//go:cgo_unsafe_args
function syscall4(fn: &LibFunc, mutable a0: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr) {
    let gp = getg()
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

//go:nowritebarrier
//go:nosplit
//go:cgo_unsafe_args
function syscall5(fn: &LibFunc, mutable a0: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr) -> (uintptr, uintptr) {
    let gp = getg()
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

//go:nowritebarrier
//go:nosplit
//go:cgo_unsafe_args
function syscall6(fn: &LibFunc, mutable a0: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr) -> (uintptr, uintptr) {
    let gp = getg()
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

//go:nosplit
function exit(code: int32) {
    let gp = getg()
    if gp != nil {
        syscall1(&libc_exit, code as uintptr)
        return
    }
    exit1(code)
}

extern function write2(fd: uintptr, p: uintptr, n: int32) -> int32

//go:nosplit
function write1(fd: uintptr, p: unsafe::Pointer, n: int32) -> int32 {
    let gp = getg()
    if gp != nil {
        let (r, errno) = syscall3(&libc_write, fd as uintptr, p as uintptr, n as uintptr)
        if r as int32 < 0 {
            return -(errno as int32)
        }
        return r as int32
    }
    return write2(fd, p as uintptr, n)
}

//go:nosplit
function read(fd: int32, p: unsafe::Pointer, n: int32) -> int32 {
    let (r, errno) = syscall3(&libc_read, fd as uintptr, p as uintptr, n as uintptr)
    if r as int32 < 0 {
        return -(errno as int32)
    }
    return r as int32
}

//go:nosplit
function open(name: &byte, mode: int32, perm: int32) -> int32 {
    let (r, _) = syscall3(&libc_open, name as unsafe::Pointer as uintptr, mode as uintptr, perm as uintptr)
    return r as int32
}

//go:nosplit
function closefd(fd: int32) -> int32 {
    let (r, _) = syscall1(&libc_close, fd as uintptr)
    return r as int32
}

//go:nosplit
function pipe() -> (int32, int32, int32) {
    let mutable p: [int32; 2] = ([int32; 2])::zero()
    let (_, err) = syscall1(&libc_pipe, noescape((&p[0]) as unsafe::Pointer) as uintptr)
    return (p[0], p[1], err as int32)
}

// mmap calls the mmap system call.
// We only pass the lower 32 bits of file offset to the
// assembly routine; the higher bits (if required), should be provided
// by the assembly routine as 0.
// The err result is an OS error code such as ENOMEM.
//go:nosplit
function mmap(addr: unsafe::Pointer, n: uintptr, prot: int32, flags: int32, fd: int32, off: uint32) -> (unsafe::Pointer, integer) {
    let (r, err0) = syscall6(&libc_mmap, addr as uintptr, n as uintptr, prot as uintptr, flags as uintptr, fd as uintptr, off as uintptr)
    if r == ~(0 as uintptr) {
        return (nil, err0 as integer)
    }
    return (r as unsafe::Pointer, err0 as integer)
}

//go:nosplit
function mprotect(addr: unsafe::Pointer, n: uintptr, prot: int32) -> (unsafe::Pointer, integer) {
    let (r, err0) = syscall3(&libc_mprotect, addr as uintptr, n as uintptr, prot as uintptr)
    if r == ~(0 as uintptr) {
        return (nil, err0 as integer)
    }
    return (r as unsafe::Pointer, err0 as integer)
}

//go:nosplit
function munmap(addr: unsafe::Pointer, n: uintptr) {
    let (r, err) = syscall2(&libc_munmap, addr as uintptr, n as uintptr)
    if r as int32 == -1 {
        println("syscall munmap failed: ", err as Hex)
        throw("syscall munmap")
    }
}

//go:nosplit
function madvise(addr: unsafe::Pointer, n: uintptr, flags: int32) {
    let (r, err) = syscall3(&libc_madvise, addr as uintptr, n as uintptr, flags as uintptr)
    if r as int32 == -1 {
        println("syscall madvise failed: ", err as Hex)
        throw("syscall madvise")
    }
}

extern function sigaction1(sig: uintptr, new: uintptr, old: uintptr)

//go:nosplit
function sigaction(sig: uintptr, new: &Sigactiont, old: &Sigactiont) {
    let gp = getg()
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

//go:nosplit
function sigaltstack(new: &Stackt, old: &Stackt) {
    let (r, err) = syscall2(&libc_sigaltstack, new as unsafe::Pointer as uintptr, old as unsafe::Pointer as uintptr)
    if r as int32 == -1 {
        println("syscall sigaltstack failed: ", err as Hex)
        throw("syscall sigaltstack")
    }
}

//go:nosplit
//go:linkname internal_cpu_getsystemcfg internal/cpu.getsystemcfg
function internal_cpu_getsystemcfg(label: uint) -> uint {
    let (r, _) = syscall1(&libc_getsystemcfg, label as uintptr)
    return r as uint
}

extern function usleep1(us: uint32)

//go:nosplit
function usleep_no_g(us: uint32) {
    usleep1(us)
}

//go:nosplit
function usleep(us: uint32) {
    let (r, err) = syscall1(&libc_usleep, us as uintptr)
    if r as int32 == -1 {
        println("syscall usleep failed: ", err as Hex)
        throw("syscall usleep")
    }
}

//go:nosplit
function clock_gettime(clockid: int32, tp: &Timespec) -> int32 {
    let (r, _) = syscall2(&libc_clock_gettime, clockid as uintptr, tp as unsafe::Pointer as uintptr)
    return r as int32
}

//go:nosplit
function setitimer(mode: int32, new: &Itimerval, old: &Itimerval) {
    let (r, err) = syscall3(&libc_setitimer, mode as uintptr, new as unsafe::Pointer as uintptr, old as unsafe::Pointer as uintptr)
    if r as int32 == -1 {
        println("syscall setitimer failed: ", err as Hex)
        throw("syscall setitimer")
    }
}

//go:nosplit
function malloc(size: uintptr) -> unsafe::Pointer {
    let (r, _) = syscall1(&libc_malloc, size)
    return r as unsafe::Pointer
}

//go:nosplit
function sem_init(sem: &Semt, pshared: int32, value: uint32) -> int32 {
    let (r, _) = syscall3(&libc_sem_init, sem as unsafe::Pointer as uintptr, pshared as uintptr, value as uintptr)
    return r as int32
}

//go:nosplit
function sem_wait(sem: &Semt) -> (int32, int32) {
    let (r, err) = syscall1(&libc_sem_wait, sem as unsafe::Pointer as uintptr)
    return (r as int32, err as int32)
}

//go:nosplit
function sem_post(sem: &Semt) -> int32 {
    let (r, _) = syscall1(&libc_sem_post, sem as unsafe::Pointer as uintptr)
    return r as int32
}

//go:nosplit
function sem_timedwait(sem: &Semt, timeout: &Timespec) -> (int32, int32) {
    let (r, err) = syscall2(&libc_sem_timedwait, sem as unsafe::Pointer as uintptr, timeout as unsafe::Pointer as uintptr)
    return (r as int32, err as int32)
}

//go:nosplit
function raise(sig: uint32) {
    let (r, err) = syscall1(&libc_raise, sig as uintptr)
    if r as int32 == -1 {
        println("syscall raise failed: ", err as Hex)
        throw("syscall raise")
    }
}

//go:nosplit
function raiseproc(sig: uint32) {
    let (pid, err) = syscall0(&libc_getpid)
    if pid as int32 == -1 {
        println("syscall getpid failed: ", err as Hex)
        throw("syscall raiseproc")
    }
    syscall2(&libc_kill, pid, sig as uintptr)
}

extern function osyield1()

//go:nosplit
function osyield_no_g() {
    osyield1()
}

//go:nosplit
function osyield() {
    let (r, err) = syscall0(&libc_sched_yield)
    if r as int32 == -1 {
        println("syscall osyield failed: ", err as Hex)
        throw("syscall osyield")
    }
}

//go:nosplit
function sysconf(name: int32) -> uintptr {
    let (r, _) = syscall1(&libc_sysconf, name as uintptr)
    if r as int32 == -1 {
        throw("syscall sysconf")
    }
    return r
}

//go:nosplit
function pthread_attr_destroy(attr: &Pthread_attr) -> int32 {
    let (r, _) = syscall1(&libpthread_attr_destroy, attr as unsafe::Pointer as uintptr)
    return r as int32
}

extern function pthread_attr_init1(attr: uintptr) -> int32

//go:nosplit
function pthread_attr_init(attr: &Pthread_attr) -> int32 {
    let gp = getg()
    if gp != nil {
        let (r, _) = syscall1(&libpthread_attr_init, attr as unsafe::Pointer as uintptr)
        return r as int32
    }
    return pthread_attr_init1(attr as unsafe::Pointer as uintptr)
}

extern function pthread_attr_setdetachstate1(attr: uintptr, state: int32) -> int32

//go:nosplit
function pthread_attr_setdetachstate(attr: &Pthread_attr, state: int32) -> int32 {
    let gp = getg()
    if gp != nil {
        let (r, _) = syscall2(&libpthread_attr_setdetachstate, attr as unsafe::Pointer as uintptr, state as uintptr)
        return r as int32
    }
    return pthread_attr_setdetachstate1(attr as unsafe::Pointer as uintptr, state)
}

//go:nosplit
function pthread_attr_setstackaddr(attr: &Pthread_attr, stk: unsafe::Pointer) -> int32 {
    let (r, _) = syscall2(&libpthread_attr_setstackaddr, attr as unsafe::Pointer as uintptr, stk as uintptr)
    return r as int32
}

//go:nosplit
function pthread_attr_getstacksize(attr: &Pthread_attr, size: &uint64) -> int32 {
    let (r, _) = syscall2(&libpthread_attr_getstacksize, attr as unsafe::Pointer as uintptr, size as unsafe::Pointer as uintptr)
    return r as int32
}

extern function pthread_attr_setstacksize1(attr: uintptr, size: uint64) -> int32

//go:nosplit
function pthread_attr_setstacksize(attr: &Pthread_attr, size: uint64) -> int32 {
    let gp = getg()
    if gp != nil {
        let (r, _) = syscall2(&libpthread_attr_setstacksize, attr as unsafe::Pointer as uintptr, size as uintptr)
        return r as int32
    }
    return pthread_attr_setstacksize1(attr as unsafe::Pointer as uintptr, size)
}

extern function pthread_create1(tid: uintptr, attr: uintptr, fn: uintptr, arg: uintptr) -> int32

//go:nosplit
function pthread_create(tid: &Pthread, attr: &Pthread_attr, fn: unsafe::Pointer, arg: unsafe::Pointer) -> int32 {
    let gp = getg()
    if gp != nil {
        let (r, _) = syscall4(&libpthread_create, tid as unsafe::Pointer as uintptr, attr as unsafe::Pointer as uintptr, fn as uintptr, arg as uintptr)
        return r as int32
    }
    return pthread_create1(tid as unsafe::Pointer as uintptr, attr as unsafe::Pointer as uintptr, fn as uintptr, arg as uintptr)
}

// On multi-thread program, sigprocmask must not be called.
// It's replaced by sigthreadmask.
extern function sigprocmask1(how: uintptr, new: uintptr, old: uintptr)

//go:nosplit
function sigprocmask(how: int32, new: &Sigset, old: &Sigset) {
    let gp = getg()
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

//go:nosplit
function pthread_self() -> Pthread {
    let (r, _) = syscall0(&libpthread_self)
    return r as Pthread
}

//go:nosplit
function signal_m(mp: &M, sig: integer) {
    syscall2(&libpthread_kill, mp.procid as Pthread as uintptr, sig as uintptr)
}
