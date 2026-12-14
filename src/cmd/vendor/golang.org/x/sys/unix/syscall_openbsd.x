// Copyright 2009,2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// OpenBSD system calls.
// This file is compiled as ordinary Go code,
// but it is also input to mksyscall,
// which parses the //sys lines and generates system call stubs.
// Note that sometimes we use a lowercase //sys name and wrap
// it in our own nicer implementation, either here or in
// syscall_bsd.go or syscall_unix.go.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/sys/unix/syscall_openbsd.go
module unix

import sort
import syscall
import unsafe

// SockaddrDatalink implements the Sockaddr interface for AF_LINK type sockets.
export struct SockaddrDatalink {
    export len: uint8,
    export family: uint8,
    export index: uint16,
    export type: uint8,
    export nlen: uint8,
    export alen: uint8,
    export slen: uint8,
    export data: [int8; 24],
    raw: RawSockaddrDatalink,
}

function any_to_sockaddr_goos(fd: integer, rsa: &RawSockaddrAny) -> (Sockaddr, Error) {
    return (nil, EAFNOSUPPORT)
}

export extern function syscall9(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr, a7: uintptr, a8: uintptr, a9: uintptr) -> (uintptr, uintptr, syscall::Errno)

function nametomib(name: string) -> ([C_int], Error) {
    let i = sort::search(sysctl_mib.length(), function(i: integer) -> boolean {
        return sysctl_mib[i].ctlname >= name
    })
    if i < sysctl_mib.length() and sysctl_mib[i].ctlname == name {
        return (sysctl_mib[i].ctloid, nil)
    }
    return (nil, EINVAL)
}

function dirent_ino(buf: [byte]) -> (uint64, boolean) {
    return read_int(buf, unsafe::offsetof(Dirent {}.fileno), unsafe::sizeof(Dirent {}.fileno))
}

function dirent_reclen(buf: [byte]) -> (uint64, boolean) {
    return read_int(buf, unsafe::offsetof(Dirent {}.reclen), unsafe::sizeof(Dirent {}.reclen))
}

function dirent_namlen(buf: [byte]) -> (uint64, boolean) {
    return read_int(buf, unsafe::offsetof(Dirent {}.namlen), unsafe::sizeof(Dirent {}.namlen))
}

export function sysctl_uvmexp(name: string) -> (&Uvmexp, Error) {
    let (mib, err) = sysctlmib(name)
    if err != nil {
        return (nil, err)
    }
    let mutable n = SIZEOF_UVMEXP as uintptr
    let mutable u = Uvmexp {}
    {
        let err = sysctl_inner(mib, (&u) as unsafe::Pointer as &byte, &n, nil, 0)
        if err != nil {
            return (nil, err)
        }
    }
    if n != SIZEOF_UVMEXP {
        return (nil, EIO)
    }
    return (&u, nil)
}

export function pipe(p: [integer]) -> Error {
    return pipe2(p, 0)
}

export function pipe2(mutable p: [integer], flags: integer) -> Error {
    if p.length() != 2 {
        return EINVAL
    }
    let mutable pp: [C_int; 2] = ([C_int; 2])::zero()
    let err = pipe2_inner(&pp, flags)
    if err == nil {
        p[0] = pp[0] as integer
        p[1] = pp[1] as integer
    }
    return err
}

export function getdirentries(fd: integer, buf: [byte], mutable basep: &uintptr) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    (n, err) = getdents(fd, buf)
    if err != nil or basep == nil {
        return (n, err)
    }
    let mutable off: int64 = 0
    (off, err) = seek(fd, 0, 1)
    if err != nil {
        *basep = ~(0 as uintptr)
        return (n, err)
    }
    *basep = off as uintptr
    if unsafe::sizeof(*basep) == 8 {
        return (n, err)
    }
    if off >> 32 != 0 {
        err = EIO
    }
    return (n, err)
}

export function sendfile(outfd: integer, infd: integer, offset: &int64, count: integer) -> (integer, Error) {
    if RACEENABLED {
        race_release_merge((&io_sync) as unsafe::Pointer)
    }
    return sendfile_inner(outfd, infd, offset, count)
}

// TODO
function sendfile_inner(outfd: integer, infd: integer, offset: &int64, count: integer) -> (integer, Error) {
    return (-1, ENOSYS)
}

export function getfsstat(mutable buf: [Statfs_t], flags: integer) -> (integer, Error) {
    let mutable bufptr: &Statfs_t = nil
    let mutable bufsize: uintptr = 0
    if buf.length() > 0 {
        bufptr = &buf[0]
        bufsize = unsafe::sizeof(Statfs_t {}) * (buf.length() as uintptr)
    }
    return getfsstat_inner(bufptr, bufsize, flags)
}

export function getresuid() -> (integer, integer, integer) {
    let mutable r: C_int = 0
    let mutable e: C_int = 0
    let mutable s: C_int = 0
    getresuid_inner(&r, &e, &s)
    return (r as integer, e as integer, s as integer)
}

export function getresgid() -> (integer, integer, integer) {
    let mutable r: C_int = 0
    let mutable e: C_int = 0
    let mutable s: C_int = 0
    getresgid_inner(&r, &e, &s)
    return (r as integer, e as integer, s as integer)
}

// fcntl_int performs a fcntl syscall on fd with the provided command and argument.
export function fcntl_int(fd: uintptr, cmd: integer, arg: integer) -> (integer, Error) {
    return fcntl(fd as integer, cmd, arg)
}

// fcntl_flock performs a fcntl syscall for the F_GETLK, F_SETLK or F_SETLKW command.
export function fcntl_flock(fd: uintptr, cmd: integer, lk: &Flock_t) -> Error {
    let (_, err) = fcntl_ptr(fd as integer, cmd, lk as unsafe::Pointer)
    return err
}

export function ppoll(mutable fds: [PollFd], timeout: &Timespec, sigmask: &Sigset_t) -> (integer, Error) {
    if fds.length() == 0 {
        return ppoll_inner(nil, 0, timeout, sigmask)
    }
    return ppoll_inner(&fds[0], fds.length(), timeout, sigmask)
}

export function uname(mutable uname: &Utsname) -> Error {
    let mutable mib: [C_int] = [CTL_KERN, KERN_OSTYPE]
    let mutable n = unsafe::sizeof(uname.sysname)
    {
        let err = sysctl_inner(mib, &uname.sysname[0], &n, nil, 0)
        if err != nil {
            return err
        }
    }
    mib = [CTL_KERN, KERN_HOSTNAME]
    n = unsafe::sizeof(uname.nodename)
    {
        let err = sysctl_inner(mib, &uname.nodename[0], &n, nil, 0)
        if err != nil {
            return err
        }
    }
    mib = [CTL_KERN, KERN_OSRELEASE]
    n = unsafe::sizeof(uname.release)
    {
        let err = sysctl_inner(mib, &uname.release[0], &n, nil, 0)
        if err != nil {
            return err
        }
    }
    mib = [CTL_KERN, KERN_VERSION]
    n = unsafe::sizeof(uname.version)
    {
        let err = sysctl_inner(mib, &uname.version[0], &n, nil, 0)
        if err != nil {
            return err
        }
    }
    for (i, b) in uname.version {
        if b == '\n' or b == '\t' {
            if i == uname.version.length() - 1 {
                uname.version[i] = 0
            } else {
                uname.version[i] = ' '
            }
        }
    }
    mib = [CTL_HW, HW_MACHINE]
    n = unsafe::sizeof(uname.machine)
    {
        let err = sysctl_inner(mib, &uname.machine[0], &n, nil, 0)
        if err != nil {
            return err
        }
    }
    return nil
}
