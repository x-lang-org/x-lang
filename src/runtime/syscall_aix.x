// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/syscall_aix.go
module runtime

import unsafe

let mutable libc_chdir: LibFunc

let mutable libc_chroot: LibFunc

let mutable libc_dup2: LibFunc

let mutable libc_execve: LibFunc

let mutable libc_fcntl: LibFunc

let mutable libc_fork: LibFunc

let mutable libc_ioctl: LibFunc

let mutable libc_setgid: LibFunc

let mutable libc_setgroups: LibFunc

let mutable libc_setrlimit: LibFunc

let mutable libc_setsid: LibFunc

let mutable libc_setuid: LibFunc

let mutable libc_setpgid: LibFunc

// Syscall is needed because some packages (like net) need it too.
// The best way is to return EINVAL and let Golang handles its failure
// If the syscall can't fail, this function can redirect it to a real syscall.
// This is exported via linkname to assembly in the syscall package.
//go:nosplit
//go:linkname syscall_syscall runtime.syscall_Syscall
function syscall_syscall(fn: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr, uintptr) {
    return (0, 0, EINVAL)
}

// This is syscall.RawSyscall, it exists to satisfy some build dependency,
// but it doesn't work.
// This is exported via linkname to assembly in the syscall package.
//go:linkname syscall_raw_syscall runtime.syscall_RawSyscall
function syscall_raw_syscall(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr, uintptr) {
    panic("RawSyscall not available on AIX")
}

// This is exported via linkname to assembly in the syscall package.
//go:nosplit
//go:cgo_unsafe_args
//go:linkname syscall_syscall6 runtime.syscall_syscall6
function syscall_syscall6(fn: uintptr, nargs: uintptr, mutable a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, uintptr) {
    let mutable c = Libcall { fn: fn, n: nargs, args: (&a1) as unsafe::Pointer as uintptr }
    entersyscallblock()
    asmcgocall((&asmsyscall6) as unsafe::Pointer, (&c) as unsafe::Pointer)
    exitsyscall()
    return (c.r1, 0, c.err)
}

// This is exported via linkname to assembly in the syscall package.
//go:nosplit
//go:cgo_unsafe_args
//go:linkname syscall_raw_syscall6 runtime.syscall_rawSyscall6
function syscall_raw_syscall6(fn: uintptr, nargs: uintptr, mutable a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, uintptr) {
    let mutable c = Libcall { fn: fn, n: nargs, args: (&a1) as unsafe::Pointer as uintptr }
    asmcgocall((&asmsyscall6) as unsafe::Pointer, (&c) as unsafe::Pointer)
    return (c.r1, 0, c.err)
}

//go:linkname syscall_chdir syscall.chdir
//go:nosplit
function syscall_chdir(path: uintptr) -> uintptr {
    let mutable err: uintptr = 0
    (_, err) = syscall1(&libc_chdir, path)
    return err
}

//go:linkname syscall_chroot1 syscall.chroot1
//go:nosplit
function syscall_chroot1(path: uintptr) -> uintptr {
    let mutable err: uintptr = 0
    (_, err) = syscall1(&libc_chroot, path)
    return err
}

// like close, but must not split stack, for fork.
//go:linkname syscall_close_fd syscall.closeFD
//go:nosplit
function syscall_close_fd(fd: int32) -> int32 {
    let (_, err) = syscall1(&libc_close, fd as uintptr)
    return err as int32
}

//go:linkname syscall_dup2child syscall.dup2child
//go:nosplit
function syscall_dup2child(old: uintptr, new: uintptr) -> (uintptr, uintptr) {
    let mutable val: uintptr = 0
    let mutable err: uintptr = 0
    (val, err) = syscall2(&libc_dup2, old, new)
    return (val, err)
}

//go:linkname syscall_execve syscall.execve
//go:nosplit
function syscall_execve(path: uintptr, argv: uintptr, envp: uintptr) -> uintptr {
    let mutable err: uintptr = 0
    (_, err) = syscall3(&libc_execve, path, argv, envp)
    return err
}

// like exit, but must not split stack, for fork.
//go:linkname syscall_exit_inner syscall.exit
//go:nosplit
function syscall_exit_inner(code: uintptr) {
    syscall1(&libc_exit, code)
}

//go:linkname syscall_fcntl1 syscall.fcntl1
//go:nosplit
function syscall_fcntl1(fd: uintptr, cmd: uintptr, arg: uintptr) -> (uintptr, uintptr) {
    let mutable val: uintptr = 0
    let mutable err: uintptr = 0
    (val, err) = syscall3(&libc_fcntl, fd, cmd, arg)
    return (val, err)
}

//go:linkname syscall_forkx syscall.forkx
//go:nosplit
function syscall_forkx(flags: uintptr) -> (uintptr, uintptr) {
    let mutable pid: uintptr = 0
    let mutable err: uintptr = 0
    (pid, err) = syscall1(&libc_fork, flags)
    return (pid, err)
}

//go:linkname syscall_getpid syscall.getpid
//go:nosplit
function syscall_getpid() -> (uintptr, uintptr) {
    let mutable pid: uintptr = 0
    let mutable err: uintptr = 0
    (pid, err) = syscall0(&libc_getpid)
    return (pid, err)
}

//go:linkname syscall_ioctl syscall.ioctl
//go:nosplit
function syscall_ioctl(fd: uintptr, req: uintptr, arg: uintptr) -> uintptr {
    let mutable err: uintptr = 0
    (_, err) = syscall3(&libc_ioctl, fd, req, arg)
    return err
}

//go:linkname syscall_setgid syscall.setgid
//go:nosplit
function syscall_setgid(gid: uintptr) -> uintptr {
    let mutable err: uintptr = 0
    (_, err) = syscall1(&libc_setgid, gid)
    return err
}

//go:linkname syscall_setgroups1 syscall.setgroups1
//go:nosplit
function syscall_setgroups1(ngid: uintptr, gid: uintptr) -> uintptr {
    let mutable err: uintptr = 0
    (_, err) = syscall2(&libc_setgroups, ngid, gid)
    return err
}

//go:linkname syscall_setrlimit1 syscall.setrlimit1
//go:nosplit
function syscall_setrlimit1(which: uintptr, lim: unsafe::Pointer) -> uintptr {
    let mutable err: uintptr = 0
    (_, err) = syscall2(&libc_setrlimit, which, lim as uintptr)
    return err
}

//go:linkname syscall_setsid syscall.setsid
//go:nosplit
function syscall_setsid() -> (uintptr, uintptr) {
    let mutable pid: uintptr = 0
    let mutable err: uintptr = 0
    (pid, err) = syscall0(&libc_setsid)
    return (pid, err)
}

//go:linkname syscall_setuid syscall.setuid
//go:nosplit
function syscall_setuid(uid: uintptr) -> uintptr {
    let mutable err: uintptr = 0
    (_, err) = syscall1(&libc_setuid, uid)
    return err
}

//go:linkname syscall_setpgid syscall.setpgid
//go:nosplit
function syscall_setpgid(pid: uintptr, pgid: uintptr) -> uintptr {
    let mutable err: uintptr = 0
    (_, err) = syscall2(&libc_setpgid, pid, pgid)
    return err
}

//go:linkname syscall_write1 syscall.write1
//go:nosplit
function syscall_write1(fd: uintptr, buf: uintptr, nbyte: uintptr) -> (uintptr, uintptr) {
    let mutable n: uintptr = 0
    let mutable err: uintptr = 0
    (n, err) = syscall3(&libc_write, fd, buf, nbyte)
    return (n, err)
}

//go:cgo_import_dynamic libc_chdir chdir "libc.a/shr_64.o"
//go:cgo_import_dynamic libc_chroot chroot "libc.a/shr_64.o"
//go:cgo_import_dynamic libc_dup2 dup2 "libc.a/shr_64.o"
//go:cgo_import_dynamic libc_execve execve "libc.a/shr_64.o"
//go:cgo_import_dynamic libc_fcntl fcntl "libc.a/shr_64.o"
//go:cgo_import_dynamic libc_fork fork "libc.a/shr_64.o"
//go:cgo_import_dynamic libc_ioctl ioctl "libc.a/shr_64.o"
//go:cgo_import_dynamic libc_setgid setgid "libc.a/shr_64.o"
//go:cgo_import_dynamic libc_setgroups setgroups "libc.a/shr_64.o"
//go:cgo_import_dynamic libc_setrlimit setrlimit "libc.a/shr_64.o"
//go:cgo_import_dynamic libc_setsid setsid "libc.a/shr_64.o"
//go:cgo_import_dynamic libc_setuid setuid "libc.a/shr_64.o"
//go:cgo_import_dynamic libc_setpgid setpgid "libc.a/shr_64.o"
//go:linkname libc_chdir libc_chdir
//go:linkname libc_chroot libc_chroot
//go:linkname libc_dup2 libc_dup2
//go:linkname libc_execve libc_execve
//go:linkname libc_fcntl libc_fcntl
//go:linkname libc_fork libc_fork
//go:linkname libc_ioctl libc_ioctl
//go:linkname libc_setgid libc_setgid
//go:linkname libc_setgroups libc_setgroups
//go:linkname libc_setrlimit libc_setrlimit
//go:linkname libc_setsid libc_setsid
//go:linkname libc_setuid libc_setuid
//go:linkname libc_setpgid libc_setpgid
