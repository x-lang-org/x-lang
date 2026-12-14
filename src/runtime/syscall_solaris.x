// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/syscall_solaris.go
module runtime

import unsafe

let mutable libc_chdir: LibcFunc

let mutable libc_chroot: LibcFunc

let mutable libc_close: LibcFunc

let mutable libc_execve: LibcFunc

let mutable libc_fcntl: LibcFunc

let mutable libc_forkx: LibcFunc

let mutable libc_gethostname: LibcFunc

let mutable libc_getpid: LibcFunc

let mutable libc_ioctl: LibcFunc

let mutable libc_setgid: LibcFunc

let mutable libc_setgroups: LibcFunc

let mutable libc_setrlimit: LibcFunc

let mutable libc_setsid: LibcFunc

let mutable libc_setuid: LibcFunc

let mutable libc_setpgid: LibcFunc

let mutable libc_syscall: LibcFunc

let mutable libc_issetugid: LibcFunc

let mutable libc_wait4: LibcFunc

//go:nosplit
//go:linkname syscall_sysvicall6 runtime.syscall_sysvicall6
//go:cgo_unsafe_args
function syscall_sysvicall6(fn: uintptr, nargs: uintptr, mutable a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, uintptr) {
    let mutable call = Libcall { fn: fn, n: nargs, args: (&a1) as unsafe::Pointer as uintptr }
    entersyscallblock()
    asmcgocall((&asmsysvicall6x) as unsafe::Pointer, (&call) as unsafe::Pointer)
    exitsyscall()
    return (call.r1, call.r2, call.err)
}

//go:nosplit
//go:linkname syscall_rawsysvicall6 runtime.syscall_rawsysvicall6
//go:cgo_unsafe_args
function syscall_rawsysvicall6(fn: uintptr, nargs: uintptr, mutable a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, uintptr) {
    let mutable call = Libcall { fn: fn, n: nargs, args: (&a1) as unsafe::Pointer as uintptr }
    asmcgocall((&asmsysvicall6x) as unsafe::Pointer, (&call) as unsafe::Pointer)
    return (call.r1, call.r2, call.err)
}

//go:nosplit
//go:linkname syscall_chdir runtime.syscall_chdir
function syscall_chdir(mutable path: uintptr) -> uintptr {
    let mutable call = Libcall { fn: (&libc_chdir) as unsafe::Pointer as uintptr, n: 1, args: (&path) as unsafe::Pointer as uintptr }
    asmcgocall((&asmsysvicall6x) as unsafe::Pointer, (&call) as unsafe::Pointer)
    return call.err
}

//go:nosplit
//go:linkname syscall_chroot runtime.syscall_chroot
function syscall_chroot(mutable path: uintptr) -> uintptr {
    let mutable call = Libcall { fn: (&libc_chroot) as unsafe::Pointer as uintptr, n: 1, args: (&path) as unsafe::Pointer as uintptr }
    asmcgocall((&asmsysvicall6x) as unsafe::Pointer, (&call) as unsafe::Pointer)
    return call.err
}

// like close, but must not split stack, for forkx.
//go:nosplit
//go:linkname syscall_close runtime.syscall_close
function syscall_close(fd: int32) -> int32 {
    return sysvicall1(&libc_close, fd as uintptr) as int32
}

const F_DUP2_FD = 0x9

//go:nosplit
//go:linkname syscall_dup2 runtime.syscall_dup2
function syscall_dup2(oldfd: uintptr, newfd: uintptr) -> (uintptr, uintptr) {
    return syscall_fcntl(oldfd, F_DUP2_FD, newfd)
}

//go:nosplit
//go:linkname syscall_execve runtime.syscall_execve
//go:cgo_unsafe_args
function syscall_execve(mutable path: uintptr, argv: uintptr, envp: uintptr) -> uintptr {
    let mutable call = Libcall { fn: (&libc_execve) as unsafe::Pointer as uintptr, n: 3, args: (&path) as unsafe::Pointer as uintptr }
    asmcgocall((&asmsysvicall6x) as unsafe::Pointer, (&call) as unsafe::Pointer)
    return call.err
}

// like exit, but must not split stack, for forkx.
//go:nosplit
//go:linkname syscall_exit_inner runtime.syscall_exit
function syscall_exit_inner(code: uintptr) {
    sysvicall1(&libc_exit, code)
}

//go:nosplit
//go:linkname syscall_fcntl runtime.syscall_fcntl
//go:cgo_unsafe_args
function syscall_fcntl(mutable fd: uintptr, cmd: uintptr, arg: uintptr) -> (uintptr, uintptr) {
    let mutable call = Libcall { fn: (&libc_fcntl) as unsafe::Pointer as uintptr, n: 3, args: (&fd) as unsafe::Pointer as uintptr }
    asmcgocall((&asmsysvicall6x) as unsafe::Pointer, (&call) as unsafe::Pointer)
    return (call.r1, call.err)
}

//go:nosplit
//go:linkname syscall_forkx runtime.syscall_forkx
function syscall_forkx(mutable flags: uintptr) -> (uintptr, uintptr) {
    let mutable call = Libcall { fn: (&libc_forkx) as unsafe::Pointer as uintptr, n: 1, args: (&flags) as unsafe::Pointer as uintptr }
    asmcgocall((&asmsysvicall6x) as unsafe::Pointer, (&call) as unsafe::Pointer)
    if call.r1 as integer != -1 {
        call.err = 0
    }
    return (call.r1, call.err)
}

//go:linkname syscall_gethostname runtime.syscall_gethostname
function syscall_gethostname() -> (string, uintptr) {
    let mutable cname = &([byte; MAXHOSTNAMELEN])::zero()
    let mutable args = ([uintptr; 2]) { (&cname[0]) as unsafe::Pointer as uintptr, MAXHOSTNAMELEN }
    let mutable call = Libcall { fn: (&libc_gethostname) as unsafe::Pointer as uintptr, n: 2, args: (&args[0]) as unsafe::Pointer as uintptr }
    entersyscallblock()
    asmcgocall((&asmsysvicall6x) as unsafe::Pointer, (&call) as unsafe::Pointer)
    exitsyscall()
    if call.r1 != 0 {
        return ("", call.err)
    }
    cname[MAXHOSTNAMELEN - 1] = 0
    return (gostringnocopy(&cname[0]), 0)
}

//go:nosplit
//go:linkname syscall_getpid runtime.syscall_getpid
function syscall_getpid() -> (uintptr, uintptr) {
    let mutable call = Libcall { fn: (&libc_getpid) as unsafe::Pointer as uintptr, n: 0, args: (&libc_getpid) as unsafe::Pointer as uintptr }
    asmcgocall((&asmsysvicall6x) as unsafe::Pointer, (&call) as unsafe::Pointer)
    return (call.r1, call.err)
}

//go:nosplit
//go:linkname syscall_ioctl runtime.syscall_ioctl
//go:cgo_unsafe_args
function syscall_ioctl(mutable fd: uintptr, req: uintptr, arg: uintptr) -> uintptr {
    let mutable call = Libcall { fn: (&libc_ioctl) as unsafe::Pointer as uintptr, n: 3, args: (&fd) as unsafe::Pointer as uintptr }
    asmcgocall((&asmsysvicall6x) as unsafe::Pointer, (&call) as unsafe::Pointer)
    return call.err
}

// This is syscall.RawSyscall, it exists to satisfy some build dependency,
// but it doesn't work.
//go:linkname syscall_rawsyscall runtime.syscall_rawsyscall
function syscall_rawsyscall(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr, uintptr) {
    panic("RawSyscall not available on Solaris")
}

// This is syscall.RawSyscall6, it exists to avoid a linker error because
// syscall.RawSyscall6 is already declared. See golang.org/issue/24357
//go:linkname syscall_rawsyscall6 runtime.syscall_rawsyscall6
function syscall_rawsyscall6(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, uintptr) {
    panic("RawSyscall6 not available on Solaris")
}

//go:nosplit
//go:linkname syscall_setgid runtime.syscall_setgid
function syscall_setgid(mutable gid: uintptr) -> uintptr {
    let mutable call = Libcall { fn: (&libc_setgid) as unsafe::Pointer as uintptr, n: 1, args: (&gid) as unsafe::Pointer as uintptr }
    asmcgocall((&asmsysvicall6x) as unsafe::Pointer, (&call) as unsafe::Pointer)
    return call.err
}

//go:nosplit
//go:linkname syscall_setgroups runtime.syscall_setgroups
//go:cgo_unsafe_args
function syscall_setgroups(mutable ngid: uintptr, gid: uintptr) -> uintptr {
    let mutable call = Libcall { fn: (&libc_setgroups) as unsafe::Pointer as uintptr, n: 2, args: (&ngid) as unsafe::Pointer as uintptr }
    asmcgocall((&asmsysvicall6x) as unsafe::Pointer, (&call) as unsafe::Pointer)
    return call.err
}

//go:nosplit
//go:linkname syscall_setrlimit runtime.syscall_setrlimit
//go:cgo_unsafe_args
function syscall_setrlimit(mutable which: uintptr, lim: unsafe::Pointer) -> uintptr {
    let mutable call = Libcall { fn: (&libc_setrlimit) as unsafe::Pointer as uintptr, n: 2, args: (&which) as unsafe::Pointer as uintptr }
    asmcgocall((&asmsysvicall6x) as unsafe::Pointer, (&call) as unsafe::Pointer)
    return call.err
}

//go:nosplit
//go:linkname syscall_setsid runtime.syscall_setsid
function syscall_setsid() -> (uintptr, uintptr) {
    let mutable call = Libcall { fn: (&libc_setsid) as unsafe::Pointer as uintptr, n: 0, args: (&libc_setsid) as unsafe::Pointer as uintptr }
    asmcgocall((&asmsysvicall6x) as unsafe::Pointer, (&call) as unsafe::Pointer)
    return (call.r1, call.err)
}

//go:nosplit
//go:linkname syscall_setuid runtime.syscall_setuid
function syscall_setuid(mutable uid: uintptr) -> uintptr {
    let mutable call = Libcall { fn: (&libc_setuid) as unsafe::Pointer as uintptr, n: 1, args: (&uid) as unsafe::Pointer as uintptr }
    asmcgocall((&asmsysvicall6x) as unsafe::Pointer, (&call) as unsafe::Pointer)
    return call.err
}

//go:nosplit
//go:linkname syscall_setpgid runtime.syscall_setpgid
//go:cgo_unsafe_args
function syscall_setpgid(mutable pid: uintptr, pgid: uintptr) -> uintptr {
    let mutable call = Libcall { fn: (&libc_setpgid) as unsafe::Pointer as uintptr, n: 2, args: (&pid) as unsafe::Pointer as uintptr }
    asmcgocall((&asmsysvicall6x) as unsafe::Pointer, (&call) as unsafe::Pointer)
    return call.err
}

//go:linkname syscall_syscall runtime.syscall_syscall
//go:cgo_unsafe_args
function syscall_syscall(mutable trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr, uintptr) {
    let mutable call = Libcall { fn: (&libc_syscall) as unsafe::Pointer as uintptr, n: 4, args: (&trap) as unsafe::Pointer as uintptr }
    entersyscallblock()
    asmcgocall((&asmsysvicall6x) as unsafe::Pointer, (&call) as unsafe::Pointer)
    exitsyscall()
    return (call.r1, call.r2, call.err)
}

//go:linkname syscall_wait4 runtime.syscall_wait4
//go:cgo_unsafe_args
function syscall_wait4(mutable pid: uintptr, wstatus: &uint32, options: uintptr, rusage: unsafe::Pointer) -> (integer, uintptr) {
    let mutable call = Libcall { fn: (&libc_wait4) as unsafe::Pointer as uintptr, n: 4, args: (&pid) as unsafe::Pointer as uintptr }
    entersyscallblock()
    asmcgocall((&asmsysvicall6x) as unsafe::Pointer, (&call) as unsafe::Pointer)
    exitsyscall()
    keep_alive(wstatus)
    keep_alive(rusage)
    return (call.r1 as integer, call.err)
}

//go:nosplit
//go:linkname syscall_write runtime.syscall_write
//go:cgo_unsafe_args
function syscall_write(mutable fd: uintptr, buf: uintptr, nbyte: uintptr) -> (uintptr, uintptr) {
    let mutable call = Libcall { fn: (&libc_write) as unsafe::Pointer as uintptr, n: 3, args: (&fd) as unsafe::Pointer as uintptr }
    asmcgocall((&asmsysvicall6x) as unsafe::Pointer, (&call) as unsafe::Pointer)
    return (call.r1, call.err)
}
