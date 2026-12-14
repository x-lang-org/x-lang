// Copyright 2009,2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// FreeBSD system calls.
// This file is compiled as ordinary Go code,
// but it is also input to mksyscall,
// which parses the //sys lines and generates system call stubs.
// Note that sometimes we use a lowercase //sys name and wrap
// it in our own nicer implementation, either here or in
// syscall_bsd.go or syscall_unix.go.

// Translated from go1.27.5 src/syscall/syscall_freebsd.go
module syscall

import unsafe

export extern function syscall(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr, Errno)

export extern function syscall6(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, Errno)

export extern function raw_syscall(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr, Errno)

export extern function raw_syscall6(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, Errno)

export struct SockaddrDatalink {
    export len: uint8,
    export family: uint8,
    export index: uint16,
    export type: uint8,
    export nlen: uint8,
    export alen: uint8,
    export slen: uint8,
    export data: [int8; 46],
    raw: RawSockaddrDatalink,
}

// Translate "kern.hostname" to []_C_int{0,1,2,3}.
function nametomib(name: string) -> ([C_int], Error) {
    let mib: [C_int] = nil
    let mutable err: Error = nil
    const SIZ = unsafe::sizeof(mib[0])
    let mutable buf: [C_int; CTL_MAXNAME + 2] = ([C_int; 26])::zero()
    let mutable n = (CTL_MAXNAME as uintptr) * SIZ
    let p = (&buf[0]) as unsafe::Pointer as &byte
    let mutable bytes: [byte] = nil
    (bytes, err) = byte_slice_from_string(name)
    if err != nil {
        return (nil, err)
    }
    {
        err = sysctl_inner([0, 3], p, &n, &bytes[0], name.length() as uintptr)
        if err != nil {
            return (nil, err)
        }
    }
    return (buf[0..<n / SIZ], nil)
}

//go:linkname dirent_ino syscall.direntIno
function dirent_ino(buf: [byte]) -> (uint64, boolean) {
    return read_int(buf, unsafe::offsetof(Dirent {}.fileno), unsafe::sizeof(Dirent {}.fileno))
}

//go:linkname dirent_reclen syscall.direntReclen
function dirent_reclen(buf: [byte]) -> (uint64, boolean) {
    return read_int(buf, unsafe::offsetof(Dirent {}.reclen), unsafe::sizeof(Dirent {}.reclen))
}

//go:linkname dirent_namlen syscall.direntNamlen
function dirent_namlen(buf: [byte]) -> (uint64, boolean) {
    return read_int(buf, unsafe::offsetof(Dirent {}.namlen), unsafe::sizeof(Dirent {}.namlen))
}

//go:linkname pipe syscall.Pipe
export function pipe(p: [integer]) -> Error {
    return pipe2(p, 0)
}

//go:linkname pipe2 syscall.Pipe2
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

//go:linkname getsockopt_ip_mreqn syscall.GetsockoptIPMreqn
export function getsockopt_ip_mreqn(fd: integer, level: integer, opt: integer) -> (&IPMreqn, Error) {
    let mutable value = IPMreqn {}
    let mutable vallen = SIZEOF_IP_MREQN as Socklen
    let errno = getsockopt(fd, level, opt, (&value) as unsafe::Pointer, &vallen)
    return (&value, errno)
}

//go:linkname setsockopt_ip_mreqn syscall.SetsockoptIPMreqn
export function setsockopt_ip_mreqn(fd: integer, level: integer, opt: integer, mreq: &IPMreqn) -> Error {
    return setsockopt(fd, level, opt, mreq as unsafe::Pointer, unsafe::sizeof(*mreq))
}

//go:linkname accept4 syscall.Accept4
export function accept4(fd: integer, flags: integer) -> (integer, Sockaddr, Error) {
    let mutable nfd: integer = 0
    let mutable sa: Sockaddr = nil
    let mutable err: Error = nil
    let mutable rsa = RawSockaddrAny {}
    let mutable len: Socklen = SIZEOF_SOCKADDR_ANY
    (nfd, err) = accept4_inner(fd, &rsa, &len, flags)
    if err != nil {
        return (nfd, sa, err)
    }
    if len > SIZEOF_SOCKADDR_ANY {
        panic("RawSockaddrAny too small")
    }
    (sa, err) = any_to_sockaddr(&rsa)
    if err != nil {
        close(nfd)
        nfd = 0
    }
    return (nfd, sa, err)
}

//go:linkname getfsstat syscall.Getfsstat
export function getfsstat(mutable buf: [Statfs_t], flags: integer) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    let mutable p0: unsafe::Pointer = nil
    let mutable bufsize: uintptr = 0
    if buf.length() > 0 {
        p0 = (&buf[0]) as unsafe::Pointer
        bufsize = unsafe::sizeof(Statfs_t {}) * (buf.length() as uintptr)
    }
    let (r0, _, e1) = syscall(SYS_GETFSSTAT, p0 as uintptr, bufsize, flags as uintptr)
    n = r0 as integer
    if e1 != 0 {
        err = e1
    }
    return (n, err)
}

//go:linkname stat syscall.Stat
export function stat(path: string, st: &Stat_t) -> Error {
    return fstatat(AT_FDCWD, path, st, 0)
}

//go:linkname lstat syscall.Lstat
export function lstat(path: string, st: &Stat_t) -> Error {
    return fstatat(AT_FDCWD, path, st, AT_SYMLINK_NOFOLLOW)
}

//go:linkname getdirentries syscall.Getdirentries
export function getdirentries(fd: integer, buf: [byte], mutable basep: &uintptr) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    if basep == nil or unsafe::sizeof(*basep) == 8 {
        return getdirentries_inner(fd, buf, basep as unsafe::Pointer as &uint64)
    }
    let mutable base: uint64 = (*basep) as uint64
    (n, err) = getdirentries_inner(fd, buf, &base)
    *basep = base as uintptr
    if base >> 32 != 0 {
        err = EIO
    }
    return (n, err)
}

//go:linkname mknod syscall.Mknod
export function mknod(path: string, mode: uint32, dev: uint64) -> Error {
    return mknodat(AT_FDCWD, path, mode, dev)
}
