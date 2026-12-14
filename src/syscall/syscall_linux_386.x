// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/syscall/syscall_linux_386.go
module syscall

import unsafe

const SYS_SETGROUPS_inner = SYS_SETGROUPS32

const SYS_CLONE3 = 435

const SYS_FACCESSAT2 = 439

const SYS_FCHMODAT2 = 452

//go:linkname set_timespec syscall.setTimespec
function set_timespec(sec: int64, nsec: int64) -> Timespec {
    return Timespec { sec: sec as int32, nsec: nsec as int32 }
}

//go:linkname set_timeval syscall.setTimeval
function set_timeval(sec: int64, usec: int64) -> Timeval {
    return Timeval { sec: sec as int32, usec: usec as int32 }
}

//go:linkname stat syscall.Stat
export function stat(path: string, stat: &Stat_t) -> Error {
    return fstatat(AT_FDCWD, path, stat, 0)
}

//go:linkname lchown syscall.Lchown
export function lchown(path: string, uid: integer, gid: integer) -> Error {
    return fchownat(AT_FDCWD, path, uid, gid, AT_SYMLINK_NOFOLLOW)
}

//go:linkname lstat syscall.Lstat
export function lstat(path: string, stat: &Stat_t) -> Error {
    return fstatat(AT_FDCWD, path, stat, AT_SYMLINK_NOFOLLOW)
}

function mmap_inner(addr: uintptr, length: uintptr, prot: integer, flags: integer, fd: integer, offset: int64) -> (uintptr, Error) {
    let page = (offset / 4096) as uintptr
    if offset != (page as int64) * 4096 {
        return (0, EINVAL)
    }
    return mmap2(addr, length, prot, flags, fd, page)
}

// Underlying system call writes to newoffset via pointer.
// Implemented in assembly to avoid allocation.
// Accessed via assembly in x/sys/unix.
//go:linkname seek_inner syscall.seek
extern function seek_inner(fd: integer, offset: int64, whence: integer) -> (int64, Errno)

//go:linkname seek syscall.Seek
export function seek(fd: integer, offset: int64, whence: integer) -> (int64, Error) {
    let mutable newoffset: int64 = 0
    let mutable errno: Errno = 0
    (newoffset, errno) = seek_inner(fd, offset, whence)
    if errno != 0 {
        return (0, errno)
    }
    return (newoffset, nil)
}

// see linux/net.h
const SOCKET = 1

const BIND = 2

const CONNECT = 3

const LISTEN = 4

const ACCEPT = 5

const GETSOCKNAME = 6

const GETPEERNAME = 7

const SOCKETPAIR = 8

const SEND = 9

const RECV = 10

const SENDTO = 11

const RECVFROM = 12

const SHUTDOWN = 13

const SETSOCKOPT = 14

const GETSOCKOPT = 15

const SENDMSG = 16

const RECVMSG = 17

const ACCEPT4 = 18

const RECVMMSG = 19

const SENDMMSG = 20

// socketcall and rawsocketcall are accessed via assembly in x/sys/unix and x/net.
//go:linkname socketcall syscall.socketcall
extern function socketcall(call: integer, a0: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr) -> (integer, Errno)

//go:linkname rawsocketcall syscall.rawsocketcall
extern function rawsocketcall(call: integer, a0: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr) -> (integer, Errno)

//go:linkname accept4_inner syscall.accept4
function accept4_inner(s: integer, rsa: &RawSockaddrAny, addrlen: &Socklen, flags: integer) -> (integer, Error) {
    let mutable fd: integer = 0
    let mutable err: Error = nil
    let mutable e: Errno = 0
    (fd, e) = socketcall(ACCEPT4, s as uintptr, rsa as unsafe::Pointer as uintptr, addrlen as unsafe::Pointer as uintptr, flags as uintptr, 0, 0)
    if e != 0 {
        err = e
    }
    return (fd, err)
}

//go:linkname getsockname_inner syscall.getsockname
function getsockname_inner(s: integer, rsa: &RawSockaddrAny, addrlen: &Socklen) -> Error {
    let mutable err: Error = nil
    let (_, e) = rawsocketcall(GETSOCKNAME, s as uintptr, rsa as unsafe::Pointer as uintptr, addrlen as unsafe::Pointer as uintptr, 0, 0, 0)
    if e != 0 {
        err = e
    }
    return err
}

//go:linkname getpeername_inner syscall.getpeername
function getpeername_inner(s: integer, rsa: &RawSockaddrAny, addrlen: &Socklen) -> Error {
    let mutable err: Error = nil
    let (_, e) = rawsocketcall(GETPEERNAME, s as uintptr, rsa as unsafe::Pointer as uintptr, addrlen as unsafe::Pointer as uintptr, 0, 0, 0)
    if e != 0 {
        err = e
    }
    return err
}

//go:linkname socketpair_inner syscall.socketpair
function socketpair_inner(domain: integer, typ: integer, flags: integer, fd: &[int32; 2]) -> Error {
    let mutable err: Error = nil
    let (_, e) = rawsocketcall(SOCKETPAIR, domain as uintptr, typ as uintptr, flags as uintptr, fd as unsafe::Pointer as uintptr, 0, 0)
    if e != 0 {
        err = e
    }
    return err
}

//go:linkname bind_inner syscall.bind
function bind_inner(s: integer, addr: unsafe::Pointer, addrlen: Socklen) -> Error {
    let mutable err: Error = nil
    let (_, e) = socketcall(BIND, s as uintptr, addr as uintptr, addrlen as uintptr, 0, 0, 0)
    if e != 0 {
        err = e
    }
    return err
}

//go:linkname connect_inner syscall.connect
function connect_inner(s: integer, addr: unsafe::Pointer, addrlen: Socklen) -> Error {
    let mutable err: Error = nil
    let (_, e) = socketcall(CONNECT, s as uintptr, addr as uintptr, addrlen as uintptr, 0, 0, 0)
    if e != 0 {
        err = e
    }
    return err
}

//go:linkname socket_inner syscall.socket
function socket_inner(domain: integer, typ: integer, proto: integer) -> (integer, Error) {
    let mutable fd: integer = 0
    let mutable err: Error = nil
    let mutable e: Errno = 0
    (fd, e) = rawsocketcall(SOCKET, domain as uintptr, typ as uintptr, proto as uintptr, 0, 0, 0)
    if e != 0 {
        err = e
    }
    return (fd, err)
}

function getsockopt(s: integer, level: integer, name: integer, val: unsafe::Pointer, vallen: &Socklen) -> Error {
    let mutable err: Error = nil
    let (_, e) = socketcall(GETSOCKOPT, s as uintptr, level as uintptr, name as uintptr, val as uintptr, vallen as unsafe::Pointer as uintptr, 0)
    if e != 0 {
        err = e
    }
    return err
}

function setsockopt(s: integer, level: integer, name: integer, val: unsafe::Pointer, vallen: uintptr) -> Error {
    let mutable err: Error = nil
    let (_, e) = socketcall(SETSOCKOPT, s as uintptr, level as uintptr, name as uintptr, val as uintptr, vallen, 0)
    if e != 0 {
        err = e
    }
    return err
}

//go:linkname recvfrom_inner syscall.recvfrom
function recvfrom_inner(s: integer, mutable p: [byte], flags: integer, from: &RawSockaddrAny, fromlen: &Socklen) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    let mutable base: uintptr = 0
    if p.length() > 0 {
        base = (&p[0]) as unsafe::Pointer as uintptr
    }
    let mutable e: Errno = 0
    (n, e) = socketcall(RECVFROM, s as uintptr, base, p.length() as uintptr, flags as uintptr, from as unsafe::Pointer as uintptr, fromlen as unsafe::Pointer as uintptr)
    if e != 0 {
        err = e
    }
    return (n, err)
}

//go:linkname sendto_inner syscall.sendto
function sendto_inner(s: integer, mutable p: [byte], flags: integer, to: unsafe::Pointer, addrlen: Socklen) -> Error {
    let mutable err: Error = nil
    let mutable base: uintptr = 0
    if p.length() > 0 {
        base = (&p[0]) as unsafe::Pointer as uintptr
    }
    let (_, e) = socketcall(SENDTO, s as uintptr, base, p.length() as uintptr, flags as uintptr, to as uintptr, addrlen as uintptr)
    if e != 0 {
        err = e
    }
    return err
}

//go:linkname recvmsg_inner syscall.recvmsg
function recvmsg_inner(s: integer, msg: &Msghdr, flags: integer) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    let mutable e: Errno = 0
    (n, e) = socketcall(RECVMSG, s as uintptr, msg as unsafe::Pointer as uintptr, flags as uintptr, 0, 0, 0)
    if e != 0 {
        err = e
    }
    return (n, err)
}

//go:linkname sendmsg_inner syscall.sendmsg
function sendmsg_inner(s: integer, msg: &Msghdr, flags: integer) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    let mutable e: Errno = 0
    (n, e) = socketcall(SENDMSG, s as uintptr, msg as unsafe::Pointer as uintptr, flags as uintptr, 0, 0, 0)
    if e != 0 {
        err = e
    }
    return (n, err)
}

//go:linkname listen syscall.Listen
export function listen(s: integer, n: integer) -> Error {
    let mutable err: Error = nil
    let (_, e) = socketcall(LISTEN, s as uintptr, n as uintptr, 0, 0, 0, 0)
    if e != 0 {
        err = e
    }
    return err
}

//go:linkname shutdown syscall.Shutdown
export function shutdown(s: integer, how: integer) -> Error {
    let mutable err: Error = nil
    let (_, e) = socketcall(SHUTDOWN, s as uintptr, how as uintptr, 0, 0, 0, 0)
    if e != 0 {
        err = e
    }
    return err
}

//go:linkname fstatfs syscall.Fstatfs
export function fstatfs(fd: integer, buf: &Statfs_t) -> Error {
    let mutable err: Error = nil
    let (_, _, e) = syscall(SYS_FSTATFS64, fd as uintptr, unsafe::sizeof(*buf), buf as unsafe::Pointer as uintptr)
    if e != 0 {
        err = e
    }
    return err
}

//go:linkname statfs syscall.Statfs
export function statfs(path: string, buf: &Statfs_t) -> Error {
    let mutable err: Error = nil
    let mutable pathp: &byte = nil
    (pathp, err) = byte_ptr_from_string(path)
    if err != nil {
        return err
    }
    let (_, _, e) = syscall(SYS_STATFS64, pathp as unsafe::Pointer as uintptr, unsafe::sizeof(*buf), buf as unsafe::Pointer as uintptr)
    if e != 0 {
        err = e
    }
    return err
}

export function (r: &PtraceRegs).pc() -> uint64 {
    return r.eip as uint32 as uint64
}

export function (mutable r: &PtraceRegs).set_pc(pc: uint64) {
    r.eip = pc as int32
}

export function (mutable iov: &Iovec).set_len(length: integer) {
    iov.len = length as uint32
}

export function (mutable msghdr: &Msghdr).set_controllen(length: integer) {
    msghdr.controllen = length as uint32
}

export function (mutable cmsg: &Cmsghdr).set_len(length: integer) {
    cmsg.len = length as uint32
}
