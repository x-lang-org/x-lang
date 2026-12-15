// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/runtime/syscall_aix.x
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
//x:nosplit
//x:linkname syscall_syscall runtime.syscall_Syscall
function syscall_syscall(fn: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr, uintptr) {
    return (0, 0, EINVAL)
}

// This is syscall.RawSyscall, it exists to satisfy some build dependency,
// but it doesn't work.
// This is exported via linkname to assembly in the syscall package.
//x:linkname syscall_raw_syscall runtime.syscall_RawSyscall
function syscall_raw_syscall(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr, uintptr) {
    panic("RawSyscall not available on AIX")
}

// This is exported via linkname to assembly in the syscall package.
//x:nosplit
//x:cgo_unsafe_args
//x:linkname syscall_syscall6 runtime.syscall_syscall6
function syscall_syscall6(fn: uintptr, nargs: uintptr, mutable a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, uintptr) {
    let mutable c = Libcall { fn: fn, n: nargs, args: (&a1) as unsafe::Pointer as uintptr }
    entersyscallblock()
    asmcgocall((&asmsyscall6) as unsafe::Pointer, (&c) as unsafe::Pointer)
    exitsyscall_inner()
    return (c.r1, 0, c.err)
}

// This is exported via linkname to assembly in the syscall package.
//x:nosplit
//x:cgo_unsafe_args
//x:linkname syscall_raw_syscall6 runtime.syscall_rawSyscall6
function syscall_raw_syscall6(fn: uintptr, nargs: uintptr, mutable a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, uintptr) {
    let mutable c = Libcall { fn: fn, n: nargs, args: (&a1) as unsafe::Pointer as uintptr }
    asmcgocall((&asmsyscall6) as unsafe::Pointer, (&c) as unsafe::Pointer)
    return (c.r1, 0, c.err)
}

//x:linkname syscall_chdir syscall.chdir
//x:nosplit
function syscall_chdir(path: uintptr) -> uintptr {
    let mutable err: uintptr = 0
    (_, err) = syscall1(&libc_chdir, path)
    return err
}

//x:linkname syscall_chroot1 syscall.chroot1
//x:nosplit
function syscall_chroot1(path: uintptr) -> uintptr {
    let mutable err: uintptr = 0
    (_, err) = syscall1(&libc_chroot, path)
    return err
}

// like close, but must not split stack, for fork.
//x:linkname syscall_close_fd syscall.closeFD
//x:nosplit
function syscall_close_fd(fd: int32) -> int32 {
    let (_, err) = syscall1(&libc_close, fd as uintptr)
    return err as int32
}

//x:linkname syscall_dup2child syscall.dup2child
//x:nosplit
function syscall_dup2child(old: uintptr, new: uintptr) -> (uintptr, uintptr) {
    let mutable val: uintptr = 0
    let mutable err: uintptr = 0
    (val, err) = syscall2(&libc_dup2, old, new)
    return (val, err)
}

//x:linkname syscall_execve syscall.execve
//x:nosplit
function syscall_execve(path: uintptr, argv: uintptr, envp: uintptr) -> uintptr {
    let mutable err: uintptr = 0
    (_, err) = syscall3(&libc_execve, path, argv, envp)
    return err
}

// like exit, but must not split stack, for fork.
//x:linkname syscall_exit_inner syscall.exit
//x:nosplit
function syscall_exit_inner(code: uintptr) {
    syscall1(&libc_exit, code)
}

//x:linkname syscall_fcntl1 syscall.fcntl1
//x:nosplit
function syscall_fcntl1(fd: uintptr, cmd: uintptr, arg: uintptr) -> (uintptr, uintptr) {
    let mutable val: uintptr = 0
    let mutable err: uintptr = 0
    (val, err) = syscall3(&libc_fcntl, fd, cmd, arg)
    return (val, err)
}

//x:linkname syscall_forkx syscall.forkx
//x:nosplit
function syscall_forkx(flags: uintptr) -> (uintptr, uintptr) {
    let mutable pid: uintptr = 0
    let mutable err: uintptr = 0
    (pid, err) = syscall1(&libc_fork, flags)
    return (pid, err)
}

//x:linkname syscall_getpid syscall.getpid
//x:nosplit
function syscall_getpid() -> (uintptr, uintptr) {
    let mutable pid: uintptr = 0
    let mutable err: uintptr = 0
    (pid, err) = syscall0(&libc_getpid)
    return (pid, err)
}

//x:linkname syscall_ioctl syscall.ioctl
//x:nosplit
function syscall_ioctl(fd: uintptr, req: uintptr, arg: uintptr) -> uintptr {
    let mutable err: uintptr = 0
    (_, err) = syscall3(&libc_ioctl, fd, req, arg)
    return err
}

//x:linkname syscall_setgid syscall.setgid
//x:nosplit
function syscall_setgid(gid: uintptr) -> uintptr {
    let mutable err: uintptr = 0
    (_, err) = syscall1(&libc_setgid, gid)
    return err
}

//x:linkname syscall_setgroups1 syscall.setgroups1
//x:nosplit
function syscall_setgroups1(ngid: uintptr, gid: uintptr) -> uintptr {
    let mutable err: uintptr = 0
    (_, err) = syscall2(&libc_setgroups, ngid, gid)
    return err
}

//x:linkname syscall_setrlimit1 syscall.setrlimit1
//x:nosplit
function syscall_setrlimit1(which: uintptr, lim: unsafe::Pointer) -> uintptr {
    let mutable err: uintptr = 0
    (_, err) = syscall2(&libc_setrlimit, which, lim as uintptr)
    return err
}

//x:linkname syscall_setsid syscall.setsid
//x:nosplit
function syscall_setsid() -> (uintptr, uintptr) {
    let mutable pid: uintptr = 0
    let mutable err: uintptr = 0
    (pid, err) = syscall0(&libc_setsid)
    return (pid, err)
}

//x:linkname syscall_setuid syscall.setuid
//x:nosplit
function syscall_setuid(uid: uintptr) -> uintptr {
    let mutable err: uintptr = 0
    (_, err) = syscall1(&libc_setuid, uid)
    return err
}

//x:linkname syscall_setpgid syscall.setpgid
//x:nosplit
function syscall_setpgid(pid: uintptr, pgid: uintptr) -> uintptr {
    let mutable err: uintptr = 0
    (_, err) = syscall2(&libc_setpgid, pid, pgid)
    return err
}

//x:linkname syscall_write1 syscall.write1
//x:nosplit
function syscall_write1(fd: uintptr, buf: uintptr, nbyte: uintptr) -> (uintptr, uintptr) {
    let mutable n: uintptr = 0
    let mutable err: uintptr = 0
    (n, err) = syscall3(&libc_write, fd, buf, nbyte)
    return (n, err)
}

//x:cgo_import_dynamic libc_chdir chdir "libc.a/shr_64.o"
//x:cgo_import_dynamic libc_chroot chroot "libc.a/shr_64.o"
//x:cgo_import_dynamic libc_dup2 dup2 "libc.a/shr_64.o"
//x:cgo_import_dynamic libc_execve execve "libc.a/shr_64.o"
//x:cgo_import_dynamic libc_fcntl fcntl "libc.a/shr_64.o"
//x:cgo_import_dynamic libc_fork fork "libc.a/shr_64.o"
//x:cgo_import_dynamic libc_ioctl ioctl "libc.a/shr_64.o"
//x:cgo_import_dynamic libc_setgid setgid "libc.a/shr_64.o"
//x:cgo_import_dynamic libc_setgroups setgroups "libc.a/shr_64.o"
//x:cgo_import_dynamic libc_setrlimit setrlimit "libc.a/shr_64.o"
//x:cgo_import_dynamic libc_setsid setsid "libc.a/shr_64.o"
//x:cgo_import_dynamic libc_setuid setuid "libc.a/shr_64.o"
//x:cgo_import_dynamic libc_setpgid setpgid "libc.a/shr_64.o"
//x:linkname libc_chdir libc_chdir
//x:linkname libc_chroot libc_chroot
//x:linkname libc_dup2 libc_dup2
//x:linkname libc_execve libc_execve
//x:linkname libc_fcntl libc_fcntl
//x:linkname libc_fork libc_fork
//x:linkname libc_ioctl libc_ioctl
//x:linkname libc_setgid libc_setgid
//x:linkname libc_setgroups libc_setgroups
//x:linkname libc_setrlimit libc_setrlimit
//x:linkname libc_setsid libc_setsid
//x:linkname libc_setuid libc_setuid
//x:linkname libc_setpgid libc_setpgid
