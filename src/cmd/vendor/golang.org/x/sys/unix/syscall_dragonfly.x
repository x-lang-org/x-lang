// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// DragonFly BSD system calls.
// This file is compiled as ordinary Go code,
// but it is also input to mksyscall,
// which parses the //sys lines and generates system call stubs.
// Note that sometimes we use a lowercase //sys name and wrap
// it in our own nicer implementation, either here or in
// syscall_bsd.go or syscall_unix.go.

// X 0.0.1 — src/cmd/vendor/golang.org/x/sys/unix/syscall_dragonfly.x
module unix

import sync as sync_pkg
import unsafe

//x:linkname osreldate_once cmd/vendor/golang.org/x/sys/unix.osreldateOnce
let mutable osreldate_once: sync_pkg::Once

let mutable osreldate: uint32

// First __DragonFly_version after September 2019 ABI changes
// http://lists.dragonflybsd.org/pipermail/users/2019-September/358280.html
const DRAGONFLY_ABI_CHANGE_VERSION = 500705

//x:linkname supports_abi cmd/vendor/golang.org/x/sys/unix.supportsABI
function supports_abi(ver: uint32) -> boolean {
    osreldate_once.do(function() {
        (osreldate, _) = sysctl_uint32("kern.osreldate")
    })
    return osreldate >= ver
}

// SockaddrDatalink implements the Sockaddr interface for AF_LINK type sockets.
export struct SockaddrDatalink {
    export len: uint8,
    export family: uint8,
    export index: uint16,
    export type: uint8,
    export nlen: uint8,
    export alen: uint8,
    export slen: uint8,
    export data: [int8; 12],
    export rcf: uint16,
    export route: [uint16; 16],
    raw: RawSockaddrDatalink,
}

//x:linkname any_to_sockaddr_goos cmd/vendor/golang.org/x/sys/unix.anyToSockaddrGOOS
function any_to_sockaddr_goos(fd: integer, rsa: &RawSockaddrAny) -> (Sockaddr, Error) {
    return (nil, EAFNOSUPPORT)
}

// Translate "kern.hostname" to []_C_int{0,1,2,3}.
function nametomib(name: string) -> ([C_int], Error) {
    let mib: [C_int] = nil
    let mutable err: Error = nil
    const SIZ = unsafe::sizeof(mib[0])
    let mutable buf: [C_int; CTL_MAXNAME + 2] = ([C_int; 14])::zero()
    let mutable n = (CTL_MAXNAME as uintptr) * SIZ
    let p = (&buf[0]) as unsafe::Pointer as &byte
    let (mutable bytes, _re_0_1) = byte_slice_from_string(name)
    err = _re_0_1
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

//x:linkname dirent_ino cmd/vendor/golang.org/x/sys/unix.direntIno
function dirent_ino(buf: [byte]) -> (uint64, boolean) {
    return read_int(buf, unsafe::offsetof(Dirent {}.fileno), unsafe::sizeof(Dirent {}.fileno))
}

//x:linkname dirent_reclen cmd/vendor/golang.org/x/sys/unix.direntReclen
function dirent_reclen(buf: [byte]) -> (uint64, boolean) {
    let (namlen, ok) = dirent_namlen(buf)
    if not ok {
        return (0, false)
    }
    return ((16 + namlen + 1 + 7) & ~(7 as uint64), true)
}

//x:linkname dirent_namlen cmd/vendor/golang.org/x/sys/unix.direntNamlen
function dirent_namlen(buf: [byte]) -> (uint64, boolean) {
    return read_int(buf, unsafe::offsetof(Dirent {}.namlen), unsafe::sizeof(Dirent {}.namlen))
}

//x:linkname pipe cmd/vendor/golang.org/x/sys/unix.Pipe
export function pipe(mutable p: [integer]) -> Error {
    let mutable err: Error = nil
    if p.length() != 2 {
        return EINVAL
    }
    let (r, w, _re_1_2) = pipe_inner()
    err = _re_1_2
    if err == nil {
        (p[0], p[1]) = (r, w)
    }
    return err
}

//x:linkname pipe2 cmd/vendor/golang.org/x/sys/unix.Pipe2
export function pipe2(mutable p: [integer], flags: integer) -> Error {
    let mutable err: Error = nil
    if p.length() != 2 {
        return EINVAL
    }
    let mutable pp: [C_int; 2] = ([C_int; 2])::zero()
    let (r, w, _re_2_2) = pipe2_inner(&pp, flags)
    err = _re_2_2
    if err == nil {
        (p[0], p[1]) = (r, w)
    }
    return err
}

//x:linkname pread_inner cmd/vendor/golang.org/x/sys/unix.pread
function pread_inner(fd: integer, p: [byte], offset: int64) -> (integer, Error) {
    return extpread(fd, p, 0, offset)
}

//x:linkname pwrite_inner cmd/vendor/golang.org/x/sys/unix.pwrite
function pwrite_inner(fd: integer, p: [byte], offset: int64) -> (integer, Error) {
    return extpwrite(fd, p, 0, offset)
}

//x:linkname accept4 cmd/vendor/golang.org/x/sys/unix.Accept4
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
    (sa, err) = any_to_sockaddr(fd, &rsa)
    if err != nil {
        close(nfd)
        nfd = 0
    }
    return (nfd, sa, err)
}

//x:linkname getfsstat cmd/vendor/golang.org/x/sys/unix.Getfsstat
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

//x:linkname sysctl_uname cmd/vendor/golang.org/x/sys/unix.sysctlUname
function sysctl_uname(mib: [C_int], old: &byte, oldlen: &uintptr) -> Error {
    let mutable err = sysctl_inner(mib, old, oldlen, nil, 0)
    if err != nil {
        if err == ENOMEM {
            err = nil
        }
    }
    return err
}

//x:linkname uname cmd/vendor/golang.org/x/sys/unix.Uname
export function uname(mutable uname: &Utsname) -> Error {
    let mutable mib: [C_int] = [CTL_KERN, KERN_OSTYPE]
    let mutable n = unsafe::sizeof(uname.sysname)
    {
        let err = sysctl_uname(mib, &uname.sysname[0], &n)
        if err != nil {
            return err
        }
    }
    uname.sysname[unsafe::sizeof(uname.sysname) - 1] = 0
    mib = [CTL_KERN, KERN_HOSTNAME]
    n = unsafe::sizeof(uname.nodename)
    {
        let err = sysctl_uname(mib, &uname.nodename[0], &n)
        if err != nil {
            return err
        }
    }
    uname.nodename[unsafe::sizeof(uname.nodename) - 1] = 0
    mib = [CTL_KERN, KERN_OSRELEASE]
    n = unsafe::sizeof(uname.release)
    {
        let err = sysctl_uname(mib, &uname.release[0], &n)
        if err != nil {
            return err
        }
    }
    uname.release[unsafe::sizeof(uname.release) - 1] = 0
    mib = [CTL_KERN, KERN_VERSION]
    n = unsafe::sizeof(uname.version)
    {
        let err = sysctl_uname(mib, &uname.version[0], &n)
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
        let err = sysctl_uname(mib, &uname.machine[0], &n)
        if err != nil {
            return err
        }
    }
    uname.machine[unsafe::sizeof(uname.machine) - 1] = 0
    return nil
}

//x:linkname sendfile cmd/vendor/golang.org/x/sys/unix.Sendfile
export function sendfile(outfd: integer, infd: integer, offset: &int64, count: integer) -> (integer, Error) {
    if RACEENABLED {
        race_release_merge((&io_sync) as unsafe::Pointer)
    }
    return sendfile_inner(outfd, infd, offset, count)
}

//x:linkname dup3 cmd/vendor/golang.org/x/sys/unix.Dup3
export function dup3(oldfd: integer, newfd: integer, flags: integer) -> Error {
    if oldfd == newfd or flags & ~O_CLOEXEC != 0 {
        return EINVAL
    }
    let mutable how = F_DUP2_FD
    if flags & O_CLOEXEC != 0 {
        how = F_DUP2_FD_CLOEXEC
    }
    let (_, err) = fcntl(oldfd, how, newfd)
    return err
}
