// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/runtime/sys_darwin.x
module runtime

import internal.abi
import internal.runtime.atomic
import unsafe

// LibcCallInfo is a structure used to pass parameters to the system call.
struct LibcCallInfo {
    fn: uintptr,
    n: uintptr,
    args: uintptr,
    r1: uintptr,
    r2: uintptr,
}

// syscall_syscalln is a wrapper around the libc call with variable arguments.
//x:linkname syscall_syscalln syscall.syscalln
//x:nosplit
//x:uintptrkeepalive
function syscall_syscalln(fn: uintptr, args: [uintptr]...) -> (uintptr, uintptr, uintptr) {
    let mutable r1: uintptr = 0
    let mutable r2: uintptr = 0
    let mutable err: uintptr = 0
    entersyscall_inner()
    (r1, r2, err) = syscall_rawsyscalln(fn, args...)
    exitsyscall_inner()
    return (r1, r2, err)
}

// syscall_rawsyscalln is a wrapper around the libc call with variable arguments.
// The scheduler is not notified about the system call.
// The syscall is executed on the current task thread rather than on a
// dedicated syscall thread.
//x:linkname syscall_rawsyscalln syscall.rawsyscalln
//x:nosplit
//x:uintptrkeepalive
function syscall_rawsyscalln(fn: uintptr, mutable args: [uintptr]...) -> (uintptr, uintptr, uintptr) {
    let mutable c = &LibcCallInfo { fn: fn, n: args.length() as uintptr }
    if c.n != 0 {
        c.args = noescape((&args[0]) as unsafe::Pointer) as uintptr
    }
    let errno = libc_call(abi::func_pcabi0(syscall_n_trampoline) as unsafe::Pointer, c as unsafe::Pointer)
    return (c.r1, c.r2, errno as uintptr)
}

//x:linkname syscall_n_trampoline runtime.syscallN_trampoline
extern function syscall_n_trampoline()

//x:linkname crypto_x509_syscall crypto/x509/internal/macos.syscall
//x:nosplit
function crypto_x509_syscall(fn: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, f1: float) -> uintptr {
    let r1: uintptr = 0
    let mutable args = struct { fn: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, f1: float, r1: uintptr } {
        fn: fn,
        a1: a1,
        a2: a2,
        a3: a3,
        a4: a4,
        a5: a5,
        f1: f1,
        r1: r1,
    }
    entersyscall_inner()
    libc_call(abi::func_pcabi0(syscall_x509) as unsafe::Pointer, (&args) as unsafe::Pointer)
    exitsyscall_inner()
    return args.r1
}

extern function syscall_x509()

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
function raise(mutable sig: uint32) {
    libc_call(abi::func_pcabi0(raise_trampoline) as unsafe::Pointer, (&sig) as unsafe::Pointer)
}

extern function raise_trampoline()

//x:nosplit
//x:cgo_unsafe_args
function pthread_self() -> Pthread {
    let mutable t: Pthread = 0
    libc_call(abi::func_pcabi0(pthread_self_trampoline) as unsafe::Pointer, (&t) as unsafe::Pointer)
    return t
}

extern function pthread_self_trampoline()

//x:nosplit
//x:cgo_unsafe_args
function pthread_kill(mutable t: Pthread, sig: uint32) {
    libc_call(abi::func_pcabi0(pthread_kill_trampoline) as unsafe::Pointer, (&t) as unsafe::Pointer)
    return
}

extern function pthread_kill_trampoline()

// osinit_hack is a clumsy hack to work around Apple libc bugs
// causing fork+exec to hang in the child process intermittently.
// See go.dev/issue/33565 and go.dev/issue/56784 for a few reports.
// The stacks obtained from the hung child processes are in
// libSystem_atfork_child, which is supposed to reinitialize various
// parts of the C library in the new process.
// One common stack dies in _notify_fork_child calling _notify_globals
// (inlined) calling _os_alloc_once, because _os_alloc_once detects that
// the once lock is held by the parent process and then calls
// _os_once_gate_corruption_abort. The allocation is setting up the
// globals for the notification subsystem. See the source code at [1].
// To work around this, we can allocate the globals earlier in the Go
// program's lifetime, before any execs are involved, by calling any
// notify routine that is exported, calls _notify_globals, and doesn't do
// anything too expensive otherwise. notify_is_valid_token(0) fits the bill.
// The other common stack dies in xpc_atfork_child calling
// _objc_msgSend_uncached which ends up in
// WAITING_FOR_ANOTHER_THREAD_TO_FINISH_CALLING_+initialize. Of course,
// whatever thread the child is waiting for is in the parent process and
// is not going to finish anything in the child process. There is no
// public source code for these routines, so it is unclear exactly what
// the problem is. An Apple engineer suggests using xpc_date_create_from_current,
// which empirically does fix the problem.
// So osinit_hack_trampoline (in sys_darwin_$GOARCH.s) calls
// notify_is_valid_token(0) and xpc_date_create_from_current(), which makes the
// fork+exec hangs stop happening. If Apple fixes the libc bug in
// some future version of macOS, then we can remove this awful code.
//x:nosplit
function osinit_hack() {
    if GOOS == "darwin" {
        libc_call(abi::func_pcabi0(osinit_hack_trampoline) as unsafe::Pointer, nil)
    }
    return
}

extern function osinit_hack_trampoline()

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

//x:nosplit
//x:cgo_unsafe_args
function mlock(mutable addr: unsafe::Pointer, n: uintptr) {
    libc_call(abi::func_pcabi0(mlock_trampoline) as unsafe::Pointer, (&addr) as unsafe::Pointer)
    keep_alive(addr)
}

extern function mlock_trampoline()

//x:linkname read_inner runtime.read
//x:nosplit
//x:cgo_unsafe_args
function read_inner(mutable fd: int32, p: unsafe::Pointer, n: int32) -> int32 {
    let ret = libc_call(abi::func_pcabi0(read_trampoline) as unsafe::Pointer, (&fd) as unsafe::Pointer)
    keep_alive(p)
    return ret
}

extern function read_trampoline()

//x:linkname pipe_inner runtime.pipe
function pipe_inner() -> (int32, int32, int32) {
    let mutable errno: int32 = 0
    let mutable p: [int32; 2] = ([int32; 2])::zero()
    errno = libc_call(abi::func_pcabi0(pipe_trampoline) as unsafe::Pointer, noescape((&p) as unsafe::Pointer))
    return (p[0], p[1], errno)
}

extern function pipe_trampoline()

//x:nosplit
//x:cgo_unsafe_args
function closefd(mutable fd: int32) -> int32 {
    return libc_call(abi::func_pcabi0(close_trampoline) as unsafe::Pointer, (&fd) as unsafe::Pointer)
}

extern function close_trampoline()

// This is exported via linkname to assembly in runtime/cgo.
//x:nosplit
//x:cgo_unsafe_args
//x:linkname exit runtime.exit
function exit(mutable code: int32) {
    libc_call(abi::func_pcabi0(exit_trampoline) as unsafe::Pointer, (&code) as unsafe::Pointer)
}

extern function exit_trampoline()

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
function write1(mutable fd: uintptr, p: unsafe::Pointer, n: int32) -> int32 {
    let ret = libc_call(abi::func_pcabi0(write_trampoline) as unsafe::Pointer, (&fd) as unsafe::Pointer)
    keep_alive(p)
    return ret
}

extern function write_trampoline()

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
function nanotime1() -> int64 {
    let mutable r = struct { t: int64, numer: uint32, denom: uint32 } {}
    libc_call(abi::func_pcabi0(nanotime_trampoline) as unsafe::Pointer, (&r) as unsafe::Pointer)
    let mutable t = r.t
    if r.numer != 1 {
        t *= r.numer as int64
    }
    if r.denom != 1 {
        t /= r.denom as int64
    }
    return t
}

extern function nanotime_trampoline()

// walltime should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - gitee.com/quant1x/gox
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname walltime runtime.walltime
//x:nosplit
//x:cgo_unsafe_args
function walltime() -> (int64, int32) {
    let mutable t = Timespec {}
    libc_call(abi::func_pcabi0(walltime_trampoline) as unsafe::Pointer, (&t) as unsafe::Pointer)
    return (t.tv_sec, t.tv_nsec as int32)
}

extern function walltime_trampoline()

//x:nosplit
//x:cgo_unsafe_args
function sigaction(mutable sig: uint32, new: &Usigactiont, old: &Usigactiont) {
    libc_call(abi::func_pcabi0(sigaction_trampoline) as unsafe::Pointer, (&sig) as unsafe::Pointer)
    keep_alive(new)
    keep_alive(old)
}

extern function sigaction_trampoline()

//x:nosplit
//x:cgo_unsafe_args
function sigprocmask(mutable how: uint32, new: &Sigset, old: &Sigset) {
    libc_call(abi::func_pcabi0(sigprocmask_trampoline) as unsafe::Pointer, (&how) as unsafe::Pointer)
    keep_alive(new)
    keep_alive(old)
}

extern function sigprocmask_trampoline()

//x:nosplit
//x:cgo_unsafe_args
function sigaltstack(mutable new: &Stackt, old: &Stackt) {
    if new != nil and new.ss_flags & SS_DISABLE != 0 and new.ss_size == 0 {
        new.ss_size = 32768
    }
    libc_call(abi::func_pcabi0(sigaltstack_trampoline) as unsafe::Pointer, (&new) as unsafe::Pointer)
    keep_alive(new)
    keep_alive(old)
}

extern function sigaltstack_trampoline()

//x:nosplit
//x:cgo_unsafe_args
function raiseproc(mutable sig: uint32) {
    libc_call(abi::func_pcabi0(raiseproc_trampoline) as unsafe::Pointer, (&sig) as unsafe::Pointer)
}

extern function raiseproc_trampoline()

//x:nosplit
//x:cgo_unsafe_args
function setitimer(mutable mode: int32, new: &Itimerval, old: &Itimerval) {
    libc_call(abi::func_pcabi0(setitimer_trampoline) as unsafe::Pointer, (&mode) as unsafe::Pointer)
    keep_alive(new)
    keep_alive(old)
}

extern function setitimer_trampoline()

//x:nosplit
//x:cgo_unsafe_args
function sysctl(mutable mib: &uint32, miblen: uint32, oldp: &byte, oldlenp: &uintptr, newp: &byte, newlen: uintptr) -> int32 {
    let ret = libc_call(abi::func_pcabi0(sysctl_trampoline) as unsafe::Pointer, (&mib) as unsafe::Pointer)
    keep_alive(mib)
    keep_alive(oldp)
    keep_alive(oldlenp)
    keep_alive(newp)
    return ret
}

extern function sysctl_trampoline()

//x:nosplit
//x:cgo_unsafe_args
function sysctlbyname(mutable name: &byte, oldp: &byte, oldlenp: &uintptr, newp: &byte, newlen: uintptr) -> int32 {
    let ret = libc_call(abi::func_pcabi0(sysctlbyname_trampoline) as unsafe::Pointer, (&name) as unsafe::Pointer)
    keep_alive(name)
    keep_alive(oldp)
    keep_alive(oldlenp)
    keep_alive(newp)
    return ret
}

extern function sysctlbyname_trampoline()

//x:nosplit
//x:cgo_unsafe_args
function fcntl_inner(fd: int32, cmd: int32, arg: int32) -> (int32, int32) {
    let mutable args = struct { fd: int32, cmd: int32, arg: int32, ret: int32, errno: int32 } { fd: fd, cmd: cmd, arg: arg, ret: 0, errno: 0 }
    libc_call(abi::func_pcabi0(fcntl_trampoline) as unsafe::Pointer, (&args) as unsafe::Pointer)
    return (args.ret, args.errno)
}

extern function fcntl_trampoline()

//x:nosplit
//x:cgo_unsafe_args
function kqueue() -> int32 {
    let v = libc_call(abi::func_pcabi0(kqueue_trampoline) as unsafe::Pointer, nil)
    return v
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
function pthread_mutex_init(mutable m: &Pthreadmutex, attr: &Pthreadmutexattr) -> int32 {
    let ret = libc_call(abi::func_pcabi0(pthread_mutex_init_trampoline) as unsafe::Pointer, (&m) as unsafe::Pointer)
    keep_alive(m)
    keep_alive(attr)
    return ret
}

extern function pthread_mutex_init_trampoline()

//x:nosplit
//x:cgo_unsafe_args
function pthread_mutex_lock(mutable m: &Pthreadmutex) -> int32 {
    let ret = libc_call(abi::func_pcabi0(pthread_mutex_lock_trampoline) as unsafe::Pointer, (&m) as unsafe::Pointer)
    keep_alive(m)
    return ret
}

extern function pthread_mutex_lock_trampoline()

//x:nosplit
//x:cgo_unsafe_args
function pthread_mutex_unlock(mutable m: &Pthreadmutex) -> int32 {
    let ret = libc_call(abi::func_pcabi0(pthread_mutex_unlock_trampoline) as unsafe::Pointer, (&m) as unsafe::Pointer)
    keep_alive(m)
    return ret
}

extern function pthread_mutex_unlock_trampoline()

//x:nosplit
//x:cgo_unsafe_args
function pthread_cond_init(mutable c: &Pthreadcond, attr: &Pthreadcondattr) -> int32 {
    let ret = libc_call(abi::func_pcabi0(pthread_cond_init_trampoline) as unsafe::Pointer, (&c) as unsafe::Pointer)
    keep_alive(c)
    keep_alive(attr)
    return ret
}

extern function pthread_cond_init_trampoline()

//x:nosplit
//x:cgo_unsafe_args
function pthread_cond_wait(mutable c: &Pthreadcond, m: &Pthreadmutex) -> int32 {
    let ret = libc_call(abi::func_pcabi0(pthread_cond_wait_trampoline) as unsafe::Pointer, (&c) as unsafe::Pointer)
    keep_alive(c)
    keep_alive(m)
    return ret
}

extern function pthread_cond_wait_trampoline()

//x:nosplit
//x:cgo_unsafe_args
function pthread_cond_timedwait_relative_np(mutable c: &Pthreadcond, m: &Pthreadmutex, t: &Timespec) -> int32 {
    let ret = libc_call(abi::func_pcabi0(pthread_cond_timedwait_relative_np_trampoline) as unsafe::Pointer, (&c) as unsafe::Pointer)
    keep_alive(c)
    keep_alive(m)
    keep_alive(t)
    return ret
}

extern function pthread_cond_timedwait_relative_np_trampoline()

//x:nosplit
//x:cgo_unsafe_args
function pthread_cond_signal(mutable c: &Pthreadcond) -> int32 {
    let ret = libc_call(abi::func_pcabi0(pthread_cond_signal_trampoline) as unsafe::Pointer, (&c) as unsafe::Pointer)
    keep_alive(c)
    return ret
}

extern function pthread_cond_signal_trampoline()

//x:nosplit
//x:cgo_unsafe_args
function arc4random_buf(mutable p: unsafe::Pointer, n: int32) {
    libc_call(abi::func_pcabi0(arc4random_buf_trampoline) as unsafe::Pointer, (&p) as unsafe::Pointer)
    keep_alive(p)
}

extern function arc4random_buf_trampoline()

//x:linkname exit_thread runtime.exitThread
// Not used on Darwin, but must be defined.
function exit_thread(wait: &atomic::Uint32) {
    throw("exitThread")
}

//x:linkname set_nonblock_inner runtime.setNonblock
//x:nosplit
function set_nonblock_inner(fd: int32) {
    let (flags, _) = fcntl_inner(fd, F_GETFL, 0)
    if flags != -1 {
        fcntl_inner(fd, F_SETFL, flags | O_NONBLOCK)
    }
}

function issetugid() -> int32 {
    return libc_call(abi::func_pcabi0(issetugid_trampoline) as unsafe::Pointer, nil)
}

extern function issetugid_trampoline()

// mach_vm_region is used to obtain virtual memory mappings for use by the
// profiling system and is only exported to runtime/pprof. It is restricted
// to obtaining mappings for the current process.
//x:linkname mach_vm_region runtime/pprof.mach_vm_region
function mach_vm_region(address: &uint64, region_size: &uint64, info: unsafe::Pointer) -> int32 {
    let mutable count: MachMsgTypeNumber = VM_REGION_BASIC_INFO_COUNT_64
    let mutable object_name: MachPort = 0
    let mutable args = struct { address: &uint64, size: &uint64, flavor: MachVMRegionFlavour, info: unsafe::Pointer, count: &MachMsgTypeNumber, object_name: &MachPort } {
        address: address,
        size: region_size,
        flavor: VM_REGION_BASIC_INFO_64,
        info: info,
        count: &count,
        object_name: &object_name,
    }
    return libc_call(abi::func_pcabi0(mach_vm_region_trampoline) as unsafe::Pointer, (&args) as unsafe::Pointer)
}

extern function mach_vm_region_trampoline()

//x:linkname proc_regionfilename runtime/pprof.proc_regionfilename
function proc_regionfilename(pid: integer, address: uint64, buf: &byte, buflen: int64) -> int32 {
    let mutable args = struct { pid: integer, address: uint64, buf: &byte, buf_size: int64 } {
        pid: pid,
        address: address,
        buf: buf,
        buf_size: buflen,
    }
    return libc_call(abi::func_pcabi0(proc_regionfilename_trampoline) as unsafe::Pointer, (&args) as unsafe::Pointer)
}

extern function proc_regionfilename_trampoline()

//x:cgo_import_dynamic libc_pthread_attr_init pthread_attr_init "/usr/lib/libSystem.B.dylib"
//x:cgo_import_dynamic libc_pthread_attr_getstacksize pthread_attr_getstacksize "/usr/lib/libSystem.B.dylib"
//x:cgo_import_dynamic libc_pthread_attr_setdetachstate pthread_attr_setdetachstate "/usr/lib/libSystem.B.dylib"
//x:cgo_import_dynamic libc_pthread_create pthread_create "/usr/lib/libSystem.B.dylib"
//x:cgo_import_dynamic libc_pthread_self pthread_self "/usr/lib/libSystem.B.dylib"
//x:cgo_import_dynamic libc_pthread_kill pthread_kill "/usr/lib/libSystem.B.dylib"
//x:cgo_import_dynamic libc_exit _exit "/usr/lib/libSystem.B.dylib"
//x:cgo_import_dynamic libc_raise raise "/usr/lib/libSystem.B.dylib"
//x:cgo_import_dynamic libc_open open "/usr/lib/libSystem.B.dylib"
//x:cgo_import_dynamic libc_close close "/usr/lib/libSystem.B.dylib"
//x:cgo_import_dynamic libc_read read "/usr/lib/libSystem.B.dylib"
//x:cgo_import_dynamic libc_write write "/usr/lib/libSystem.B.dylib"
//x:cgo_import_dynamic libc_pipe pipe "/usr/lib/libSystem.B.dylib"
//x:cgo_import_dynamic libc_mmap mmap "/usr/lib/libSystem.B.dylib"
//x:cgo_import_dynamic libc_munmap munmap "/usr/lib/libSystem.B.dylib"
//x:cgo_import_dynamic libc_madvise madvise "/usr/lib/libSystem.B.dylib"
//x:cgo_import_dynamic libc_mlock mlock "/usr/lib/libSystem.B.dylib"
//x:cgo_import_dynamic libc_error __error "/usr/lib/libSystem.B.dylib"
//x:cgo_import_dynamic libc_usleep usleep "/usr/lib/libSystem.B.dylib"
//x:cgo_import_dynamic libc_proc_regionfilename proc_regionfilename "/usr/lib/libSystem.B.dylib"
//x:cgo_import_dynamic libc_mach_task_self_ mach_task_self_ "/usr/lib/libSystem.B.dylib""
//x:cgo_import_dynamic libc_mach_vm_region mach_vm_region "/usr/lib/libSystem.B.dylib""
//x:cgo_import_dynamic libc_mach_timebase_info mach_timebase_info "/usr/lib/libSystem.B.dylib"
//x:cgo_import_dynamic libc_mach_absolute_time mach_absolute_time "/usr/lib/libSystem.B.dylib"
//x:cgo_import_dynamic libc_clock_gettime clock_gettime "/usr/lib/libSystem.B.dylib"
//x:cgo_import_dynamic libc_sigaction sigaction "/usr/lib/libSystem.B.dylib"
//x:cgo_import_dynamic libc_pthread_sigmask pthread_sigmask "/usr/lib/libSystem.B.dylib"
//x:cgo_import_dynamic libc_sigaltstack sigaltstack "/usr/lib/libSystem.B.dylib"
//x:cgo_import_dynamic libc_getpid getpid "/usr/lib/libSystem.B.dylib"
//x:cgo_import_dynamic libc_kill kill "/usr/lib/libSystem.B.dylib"
//x:cgo_import_dynamic libc_setitimer setitimer "/usr/lib/libSystem.B.dylib"
//x:cgo_import_dynamic libc_sysctl sysctl "/usr/lib/libSystem.B.dylib"
//x:cgo_import_dynamic libc_sysctlbyname sysctlbyname "/usr/lib/libSystem.B.dylib"
//x:cgo_import_dynamic libc_fcntl fcntl "/usr/lib/libSystem.B.dylib"
//x:cgo_import_dynamic libc_kqueue kqueue "/usr/lib/libSystem.B.dylib"
//x:cgo_import_dynamic libc_kevent kevent "/usr/lib/libSystem.B.dylib"
//x:cgo_import_dynamic libc_pthread_mutex_init pthread_mutex_init "/usr/lib/libSystem.B.dylib"
//x:cgo_import_dynamic libc_pthread_mutex_lock pthread_mutex_lock "/usr/lib/libSystem.B.dylib"
//x:cgo_import_dynamic libc_pthread_mutex_unlock pthread_mutex_unlock "/usr/lib/libSystem.B.dylib"
//x:cgo_import_dynamic libc_pthread_cond_init pthread_cond_init "/usr/lib/libSystem.B.dylib"
//x:cgo_import_dynamic libc_pthread_cond_wait pthread_cond_wait "/usr/lib/libSystem.B.dylib"
//x:cgo_import_dynamic libc_pthread_cond_timedwait_relative_np pthread_cond_timedwait_relative_np "/usr/lib/libSystem.B.dylib"
//x:cgo_import_dynamic libc_pthread_cond_signal pthread_cond_signal "/usr/lib/libSystem.B.dylib"
//x:cgo_import_dynamic libc_arc4random_buf arc4random_buf "/usr/lib/libSystem.B.dylib"
//x:cgo_import_dynamic libc_notify_is_valid_token notify_is_valid_token "/usr/lib/libSystem.B.dylib"
//x:cgo_import_dynamic libc_xpc_date_create_from_current xpc_date_create_from_current "/usr/lib/libSystem.B.dylib"
//x:cgo_import_dynamic libc_issetugid issetugid "/usr/lib/libSystem.B.dylib"
