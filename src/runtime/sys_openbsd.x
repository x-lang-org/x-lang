// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/runtime/sys_openbsd.x
module runtime

import internal.abi
import internal.runtime.atomic
import unsafe

//x:nosplit
//x:cgo_unsafe_args
function pthread_attr_init(mutable attr: &Pthreadattr) -> int32 {
    let ret = libc_call(abi::func_pcabi0(pthread_attr_init_trampoline) as unsafe::Pointer, (&attr) as unsafe::Pointer)
    keep_alive(attr)
    return ret
}

extern function pthread_attr_init_trampoline()

//x:nosplit
//x:cgo_unsafe_args
function pthread_attr_destroy(mutable attr: &Pthreadattr) -> int32 {
    let ret = libc_call(abi::func_pcabi0(pthread_attr_destroy_trampoline) as unsafe::Pointer, (&attr) as unsafe::Pointer)
    keep_alive(attr)
    return ret
}

extern function pthread_attr_destroy_trampoline()

//x:nosplit
//x:cgo_unsafe_args
function pthread_attr_getstacksize(mutable attr: &Pthreadattr, size: &uintptr) -> int32 {
    let ret = libc_call(abi::func_pcabi0(pthread_attr_getstacksize_trampoline) as unsafe::Pointer, (&attr) as unsafe::Pointer)
    keep_alive(attr)
    keep_alive(size)
    return ret
}

extern function pthread_attr_getstacksize_trampoline()

//x:nosplit
//x:cgo_unsafe_args
function pthread_attr_setdetachstate(mutable attr: &Pthreadattr, state: integer) -> int32 {
    let ret = libc_call(abi::func_pcabi0(pthread_attr_setdetachstate_trampoline) as unsafe::Pointer, (&attr) as unsafe::Pointer)
    keep_alive(attr)
    return ret
}

extern function pthread_attr_setdetachstate_trampoline()

//x:nosplit
//x:cgo_unsafe_args
function pthread_create(mutable attr: &Pthreadattr, start: uintptr, arg: unsafe::Pointer) -> int32 {
    let ret = libc_call(abi::func_pcabi0(pthread_create_trampoline) as unsafe::Pointer, (&attr) as unsafe::Pointer)
    keep_alive(attr)
    keep_alive(arg)
    return ret
}

extern function pthread_create_trampoline()

//x:nosplit
//x:cgo_unsafe_args
function thrsleep(mutable ident: uintptr, clock_id: int32, tsp: &Timespec, lock: uintptr, abort: &uint32) -> int32 {
    let ret = libc_call(abi::func_pcabi0(thrsleep_trampoline) as unsafe::Pointer, (&ident) as unsafe::Pointer)
    keep_alive(tsp)
    keep_alive(abort)
    return ret
}

extern function thrsleep_trampoline()

//x:nosplit
//x:cgo_unsafe_args
function thrwakeup(mutable ident: uintptr, n: int32) -> int32 {
    return libc_call(abi::func_pcabi0(thrwakeup_trampoline) as unsafe::Pointer, (&ident) as unsafe::Pointer)
}

extern function thrwakeup_trampoline()

//x:nosplit
function osyield() {
    libc_call(abi::func_pcabi0(sched_yield_trampoline) as unsafe::Pointer, nil as unsafe::Pointer)
}

extern function sched_yield_trampoline()

//x:nosplit
function osyield_no_g() {
    asmcgocall(abi::func_pcabi0(sched_yield_trampoline) as unsafe::Pointer, nil as unsafe::Pointer)
}

// This is exported via linkname to assembly in runtime/cgo.
//x:linkname exit runtime.exit
//x:nosplit
//x:cgo_unsafe_args
function exit(mutable code: int32) {
    libc_call(abi::func_pcabi0(exit_trampoline) as unsafe::Pointer, (&code) as unsafe::Pointer)
}

extern function exit_trampoline()

//x:nosplit
//x:cgo_unsafe_args
function getthrid() -> int32 {
    let mutable tid: int32 = 0
    libc_call(abi::func_pcabi0(getthrid_trampoline) as unsafe::Pointer, (&tid) as unsafe::Pointer)
    return tid
}

extern function getthrid_trampoline()

//x:nosplit
//x:cgo_unsafe_args
function raiseproc(mutable sig: uint32) {
    libc_call(abi::func_pcabi0(raiseproc_trampoline) as unsafe::Pointer, (&sig) as unsafe::Pointer)
}

extern function raiseproc_trampoline()

//x:nosplit
//x:cgo_unsafe_args
function thrkill(mutable tid: int32, sig: integer) {
    libc_call(abi::func_pcabi0(thrkill_trampoline) as unsafe::Pointer, (&tid) as unsafe::Pointer)
}

extern function thrkill_trampoline()

//x:linkname mmap_inner runtime.mmap
// mmap_inner is used to do low-level memory allocation via mmap. Don't allow stack
// splits, since this function (used by sysAlloc) is called in a lot of low-level
// parts of the runtime and callers often assume it won't acquire any locks.
//x:nosplit
function mmap_inner(addr: unsafe::Pointer, n: uintptr, prot: int32, flags: int32, fd: int32, off: uint32) -> (unsafe::Pointer, integer) {
    let mutable args = struct { addr: unsafe::Pointer, n: uintptr, prot: int32, flags: int32, fd: int32, off: uint32, ret1: unsafe::Pointer, ret2: integer } {
        addr: addr,
        n: n,
        prot: prot,
        flags: flags,
        fd: fd,
        off: off,
        ret1: nil,
        ret2: 0,
    }
    libc_call(abi::func_pcabi0(mmap_trampoline) as unsafe::Pointer, (&args) as unsafe::Pointer)
    keep_alive(addr)
    return (args.ret1, args.ret2)
}

extern function mmap_trampoline()

//x:linkname munmap_inner runtime.munmap
//x:nosplit
//x:cgo_unsafe_args
function munmap_inner(mutable addr: unsafe::Pointer, n: uintptr) {
    libc_call(abi::func_pcabi0(munmap_trampoline) as unsafe::Pointer, (&addr) as unsafe::Pointer)
    keep_alive(addr)
}

extern function munmap_trampoline()

//x:nosplit
//x:cgo_unsafe_args
function madvise(mutable addr: unsafe::Pointer, n: uintptr, flags: int32) {
    libc_call(abi::func_pcabi0(madvise_trampoline) as unsafe::Pointer, (&addr) as unsafe::Pointer)
    keep_alive(addr)
}

extern function madvise_trampoline()

//x:linkname open_inner runtime.open
//x:nosplit
//x:cgo_unsafe_args
function open_inner(mutable name: &byte, mode: int32, perm: int32) -> int32 {
    let mutable ret: int32 = 0
    ret = libc_call(abi::func_pcabi0(open_trampoline) as unsafe::Pointer, (&name) as unsafe::Pointer)
    keep_alive(name)
    return ret
}

extern function open_trampoline()

//x:nosplit
//x:cgo_unsafe_args
function closefd(mutable fd: int32) -> int32 {
    return libc_call(abi::func_pcabi0(close_trampoline) as unsafe::Pointer, (&fd) as unsafe::Pointer)
}

extern function close_trampoline()

//x:linkname read_inner runtime.read
//x:nosplit
//x:cgo_unsafe_args
function read_inner(mutable fd: int32, p: unsafe::Pointer, n: int32) -> int32 {
    let ret = libc_call(abi::func_pcabi0(read_trampoline) as unsafe::Pointer, (&fd) as unsafe::Pointer)
    keep_alive(p)
    return ret
}

extern function read_trampoline()

//x:nosplit
//x:cgo_unsafe_args
function write1(mutable fd: uintptr, p: unsafe::Pointer, n: int32) -> int32 {
    let ret = libc_call(abi::func_pcabi0(write_trampoline) as unsafe::Pointer, (&fd) as unsafe::Pointer)
    keep_alive(p)
    return ret
}

extern function write_trampoline()

function pipe2(flags: int32) -> (int32, int32, int32) {
    let mutable errno: int32 = 0
    let mutable p: [int32; 2] = ([int32; 2])::zero()
    let mutable args = struct { p: unsafe::Pointer, flags: int32 } { p: noescape((&p) as unsafe::Pointer), flags: flags }
    errno = libc_call(abi::func_pcabi0(pipe2_trampoline) as unsafe::Pointer, (&args) as unsafe::Pointer)
    return (p[0], p[1], errno)
}

extern function pipe2_trampoline()

//x:nosplit
//x:cgo_unsafe_args
function setitimer(mutable mode: int32, new: &Itimerval, old: &Itimerval) {
    libc_call(abi::func_pcabi0(setitimer_trampoline) as unsafe::Pointer, (&mode) as unsafe::Pointer)
    keep_alive(new)
    keep_alive(old)
}

extern function setitimer_trampoline()

//x:linkname usleep_inner runtime.usleep
//x:nosplit
//x:cgo_unsafe_args
function usleep_inner(mutable usec: uint32) {
    libc_call(abi::func_pcabi0(usleep_trampoline) as unsafe::Pointer, (&usec) as unsafe::Pointer)
}

extern function usleep_trampoline()

//x:nosplit
//x:cgo_unsafe_args
function usleep_no_g(mutable usec: uint32) {
    asmcgocall_no_g(abi::func_pcabi0(usleep_trampoline) as unsafe::Pointer, (&usec) as unsafe::Pointer)
}

//x:nosplit
//x:cgo_unsafe_args
function sysctl(mutable mib: &uint32, miblen: uint32, out: &byte, size: &uintptr, dst: &byte, ndst: uintptr) -> int32 {
    let ret = libc_call(abi::func_pcabi0(sysctl_trampoline) as unsafe::Pointer, (&mib) as unsafe::Pointer)
    keep_alive(mib)
    keep_alive(out)
    keep_alive(size)
    keep_alive(dst)
    return ret
}

extern function sysctl_trampoline()

//x:nosplit
//x:cgo_unsafe_args
function fcntl_inner(fd: int32, cmd: int32, arg: int32) -> (int32, int32) {
    let mutable args = struct { fd: int32, cmd: int32, arg: int32, ret: int32, errno: int32 } { fd: fd, cmd: cmd, arg: arg, ret: 0, errno: 0 }
    libc_call(abi::func_pcabi0(fcntl_trampoline) as unsafe::Pointer, (&args) as unsafe::Pointer)
    return (args.ret, args.errno)
}

extern function fcntl_trampoline()

//x:nosplit
function nanotime1() -> int64 {
    let mutable ts = Timespec {}
    let mutable args = struct { clock_id: int32, tp: unsafe::Pointer } { clock_id: CLOCK_MONOTONIC, tp: (&ts) as unsafe::Pointer }
    {
        let errno = libc_call(abi::func_pcabi0(clock_gettime_trampoline) as unsafe::Pointer, (&args) as unsafe::Pointer)
        if errno < 0 {
            systemstack(function() {
                println("runtime: errno", -errno)
                throw("clock_gettime failed")
            })
        }
    }
    return ts.tv_sec * 1e9 + (ts.tv_nsec as int64)
}

extern function clock_gettime_trampoline()

//x:nosplit
function walltime() -> (int64, int32) {
    let mutable ts = Timespec {}
    let mutable args = struct { clock_id: int32, tp: unsafe::Pointer } { clock_id: CLOCK_REALTIME, tp: (&ts) as unsafe::Pointer }
    {
        let errno = libc_call(abi::func_pcabi0(clock_gettime_trampoline) as unsafe::Pointer, (&args) as unsafe::Pointer)
        if errno < 0 {
            systemstack(function() {
                println("runtime: errno", -errno)
                throw("clock_gettime failed")
            })
        }
    }
    return (ts.tv_sec, ts.tv_nsec as int32)
}

//x:nosplit
//x:cgo_unsafe_args
function kqueue() -> int32 {
    return libc_call(abi::func_pcabi0(kqueue_trampoline) as unsafe::Pointer, nil)
}

extern function kqueue_trampoline()

//x:nosplit
//x:cgo_unsafe_args
function kevent(mutable kq: int32, ch: &Keventt, nch: int32, ev: &Keventt, nev: int32, ts: &Timespec) -> int32 {
    let ret = libc_call(abi::func_pcabi0(kevent_trampoline) as unsafe::Pointer, (&kq) as unsafe::Pointer)
    keep_alive(ch)
    keep_alive(ev)
    keep_alive(ts)
    return ret
}

extern function kevent_trampoline()

//x:nosplit
//x:cgo_unsafe_args
function sigaction(mutable sig: uint32, new: &Sigactiont, old: &Sigactiont) {
    libc_call(abi::func_pcabi0(sigaction_trampoline) as unsafe::Pointer, (&sig) as unsafe::Pointer)
    keep_alive(new)
    keep_alive(old)
}

extern function sigaction_trampoline()

//x:nosplit
//x:cgo_unsafe_args
function sigprocmask(mutable how: uint32, new: &Sigset, old: &Sigset) {
    asmcgocall_no_g(abi::func_pcabi0(sigprocmask_trampoline) as unsafe::Pointer, (&how) as unsafe::Pointer)
    keep_alive(new)
    keep_alive(old)
}

extern function sigprocmask_trampoline()

//x:nosplit
//x:cgo_unsafe_args
function sigaltstack(mutable new: &Stackt, old: &Stackt) {
    libc_call(abi::func_pcabi0(sigaltstack_trampoline) as unsafe::Pointer, (&new) as unsafe::Pointer)
    keep_alive(new)
    keep_alive(old)
}

extern function sigaltstack_trampoline()

//x:linkname exit_thread runtime.exitThread
// Not used on OpenBSD, but must be defined.
function exit_thread(wait: &atomic::Uint32) {
    throw("exitThread")
}

//x:nosplit
//x:cgo_unsafe_args
function issetugid() -> int32 {
    let mutable ret: int32 = 0
    libc_call(abi::func_pcabi0(issetugid_trampoline) as unsafe::Pointer, (&ret) as unsafe::Pointer)
    return ret
}

extern function issetugid_trampoline()

// golang.org/x/sys linknames syscall_syscall
// (in addition to standard package syscall).
// Do not remove or change the type signature.
//x:linkname syscall_syscall syscall.syscall
//x:nosplit
//x:cgo_unsafe_args
function syscall_syscall(mutable fn: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr, uintptr) {
    let r1: uintptr = 0
    let r2: uintptr = 0
    let err: uintptr = 0
    entersyscall_inner()
    libc_call(abi::func_pcabi0(syscall) as unsafe::Pointer, (&fn) as unsafe::Pointer)
    exitsyscall_inner()
    return (r1, r2, err)
}

extern function syscall()

//x:linkname syscall_syscall_x syscall.syscallX
//x:nosplit
//x:cgo_unsafe_args
function syscall_syscall_x(mutable fn: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr, uintptr) {
    let r1: uintptr = 0
    let r2: uintptr = 0
    let err: uintptr = 0
    entersyscall_inner()
    libc_call(abi::func_pcabi0(syscall_x) as unsafe::Pointer, (&fn) as unsafe::Pointer)
    exitsyscall_inner()
    return (r1, r2, err)
}

//x:linkname syscall_x runtime.syscallX
extern function syscall_x()

// golang.org/x/sys linknames syscall.syscall6
// (in addition to standard package syscall).
// Do not remove or change the type signature.
//x:linkname syscall_syscall6 syscall.syscall6
//x:nosplit
//x:cgo_unsafe_args
function syscall_syscall6(mutable fn: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, uintptr) {
    let r1: uintptr = 0
    let r2: uintptr = 0
    let err: uintptr = 0
    entersyscall_inner()
    libc_call(abi::func_pcabi0(syscall6) as unsafe::Pointer, (&fn) as unsafe::Pointer)
    exitsyscall_inner()
    return (r1, r2, err)
}

extern function syscall6()

//x:linkname syscall_syscall6_x syscall.syscall6X
//x:nosplit
//x:cgo_unsafe_args
function syscall_syscall6_x(mutable fn: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, uintptr) {
    let r1: uintptr = 0
    let r2: uintptr = 0
    let err: uintptr = 0
    entersyscall_inner()
    libc_call(abi::func_pcabi0(syscall6_x) as unsafe::Pointer, (&fn) as unsafe::Pointer)
    exitsyscall_inner()
    return (r1, r2, err)
}

//x:linkname syscall6_x runtime.syscall6X
extern function syscall6_x()

// golang.org/x/sys linknames syscall.syscall10
// (in addition to standard package syscall).
// Do not remove or change the type signature.
//x:linkname syscall_syscall10 syscall.syscall10
//x:nosplit
//x:cgo_unsafe_args
function syscall_syscall10(mutable fn: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr, a7: uintptr, a8: uintptr, a9: uintptr, a10: uintptr) -> (uintptr, uintptr, uintptr) {
    let r1: uintptr = 0
    let r2: uintptr = 0
    let err: uintptr = 0
    entersyscall_inner()
    libc_call(abi::func_pcabi0(syscall10) as unsafe::Pointer, (&fn) as unsafe::Pointer)
    exitsyscall_inner()
    return (r1, r2, err)
}

extern function syscall10()

//x:linkname syscall_syscall10_x syscall.syscall10X
//x:nosplit
//x:cgo_unsafe_args
function syscall_syscall10_x(mutable fn: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr, a7: uintptr, a8: uintptr, a9: uintptr, a10: uintptr) -> (uintptr, uintptr, uintptr) {
    let r1: uintptr = 0
    let r2: uintptr = 0
    let err: uintptr = 0
    entersyscall_inner()
    libc_call(abi::func_pcabi0(syscall10_x) as unsafe::Pointer, (&fn) as unsafe::Pointer)
    exitsyscall_inner()
    return (r1, r2, err)
}

//x:linkname syscall10_x runtime.syscall10X
extern function syscall10_x()

// golang.org/x/sys linknames syscall_rawSyscall
// (in addition to standard package syscall).
// Do not remove or change the type signature.
//x:linkname syscall_raw_syscall syscall.rawSyscall
//x:nosplit
//x:cgo_unsafe_args
function syscall_raw_syscall(mutable fn: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr, uintptr) {
    let r1: uintptr = 0
    let r2: uintptr = 0
    let err: uintptr = 0
    libc_call(abi::func_pcabi0(syscall) as unsafe::Pointer, (&fn) as unsafe::Pointer)
    return (r1, r2, err)
}

// golang.org/x/sys linknames syscall_rawSyscall6
// (in addition to standard package syscall).
// Do not remove or change the type signature.
//x:linkname syscall_raw_syscall6 syscall.rawSyscall6
//x:nosplit
//x:cgo_unsafe_args
function syscall_raw_syscall6(mutable fn: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, uintptr) {
    let r1: uintptr = 0
    let r2: uintptr = 0
    let err: uintptr = 0
    libc_call(abi::func_pcabi0(syscall6) as unsafe::Pointer, (&fn) as unsafe::Pointer)
    return (r1, r2, err)
}

//x:linkname syscall_raw_syscall6_x syscall.rawSyscall6X
//x:nosplit
//x:cgo_unsafe_args
function syscall_raw_syscall6_x(mutable fn: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, uintptr) {
    let r1: uintptr = 0
    let r2: uintptr = 0
    let err: uintptr = 0
    libc_call(abi::func_pcabi0(syscall6_x) as unsafe::Pointer, (&fn) as unsafe::Pointer)
    return (r1, r2, err)
}

//x:linkname syscall_raw_syscall10_x syscall.rawSyscall10X
//x:nosplit
//x:cgo_unsafe_args
function syscall_raw_syscall10_x(mutable fn: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr, a7: uintptr, a8: uintptr, a9: uintptr, a10: uintptr) -> (uintptr, uintptr, uintptr) {
    let r1: uintptr = 0
    let r2: uintptr = 0
    let err: uintptr = 0
    libc_call(abi::func_pcabi0(syscall10_x) as unsafe::Pointer, (&fn) as unsafe::Pointer)
    return (r1, r2, err)
}

//x:cgo_import_dynamic libc_pthread_attr_init pthread_attr_init "libpthread.so"
//x:cgo_import_dynamic libc_pthread_attr_destroy pthread_attr_destroy "libpthread.so"
//x:cgo_import_dynamic libc_pthread_attr_getstacksize pthread_attr_getstacksize "libpthread.so"
//x:cgo_import_dynamic libc_pthread_attr_setdetachstate pthread_attr_setdetachstate "libpthread.so"
//x:cgo_import_dynamic libc_pthread_create pthread_create "libpthread.so"
//x:cgo_import_dynamic libc_pthread_sigmask pthread_sigmask "libpthread.so"
//x:cgo_import_dynamic libc_thrsleep __thrsleep "libc.so"
//x:cgo_import_dynamic libc_thrwakeup __thrwakeup "libc.so"
//x:cgo_import_dynamic libc_sched_yield sched_yield "libc.so"
//x:cgo_import_dynamic libc_errno __errno "libc.so"
//x:cgo_import_dynamic libc_exit exit "libc.so"
//x:cgo_import_dynamic libc_getthrid getthrid "libc.so"
//x:cgo_import_dynamic libc_sched_yield sched_yield "libc.so"
//x:cgo_import_dynamic libc_thrkill thrkill "libc.so"
//x:cgo_import_dynamic libc_mmap mmap "libc.so"
//x:cgo_import_dynamic libc_munmap munmap "libc.so"
//x:cgo_import_dynamic libc_madvise madvise "libc.so"
//x:cgo_import_dynamic libc_open open "libc.so"
//x:cgo_import_dynamic libc_close close "libc.so"
//x:cgo_import_dynamic libc_read read "libc.so"
//x:cgo_import_dynamic libc_write write "libc.so"
//x:cgo_import_dynamic libc_pipe2 pipe2 "libc.so"
//x:cgo_import_dynamic libc_clock_gettime clock_gettime "libc.so"
//x:cgo_import_dynamic libc_setitimer setitimer "libc.so"
//x:cgo_import_dynamic libc_usleep usleep "libc.so"
//x:cgo_import_dynamic libc_sysctl sysctl "libc.so"
//x:cgo_import_dynamic libc_fcntl fcntl "libc.so"
//x:cgo_import_dynamic libc_getpid getpid "libc.so"
//x:cgo_import_dynamic libc_kill kill "libc.so"
//x:cgo_import_dynamic libc_kqueue kqueue "libc.so"
//x:cgo_import_dynamic libc_kevent kevent "libc.so"
//x:cgo_import_dynamic libc_sigaction sigaction "libc.so"
//x:cgo_import_dynamic libc_sigaltstack sigaltstack "libc.so"
//x:cgo_import_dynamic libc_issetugid issetugid "libc.so"
//x:cgo_import_dynamic _ _ "libpthread.so"
//x:cgo_import_dynamic _ _ "libc.so"
