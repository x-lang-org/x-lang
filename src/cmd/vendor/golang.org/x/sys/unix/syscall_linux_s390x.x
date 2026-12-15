// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build s390x && linux

// X 0.0.2 — src/cmd/vendor/golang.org/x/sys/unix/syscall_linux_s390x.x
module unix

import unsafe

//x:linkname time cmd/vendor/golang.org/x/sys/unix.Time
export function time(mutable t: &Time_t) -> (Time_t, Error) {
    let mutable err: Error = nil
    let mutable tv = Timeval {}
    err = gettimeofday(&tv)
    if err != nil {
        return (0, err)
    }
    if t != nil {
        *t = tv.sec as Time_t
    }
    return (tv.sec as Time_t, nil)
}

//x:linkname set_timespec cmd/vendor/golang.org/x/sys/unix.setTimespec
function set_timespec(sec: int64, nsec: int64) -> Timespec {
    return Timespec { sec: sec, nsec: nsec }
}

//x:linkname set_timeval cmd/vendor/golang.org/x/sys/unix.setTimeval
function set_timeval(sec: int64, usec: int64) -> Timeval {
    return Timeval { sec: sec, usec: usec }
}

//x:linkname ioperm cmd/vendor/golang.org/x/sys/unix.Ioperm
export function ioperm(from: integer, num: integer, on: integer) -> Error {
    return ENOSYS
}

//x:linkname iopl cmd/vendor/golang.org/x/sys/unix.Iopl
export function iopl(level: integer) -> Error {
    return ENOSYS
}

export function (r: &PtraceRegs).pc() -> uint64 {
    return r.psw.addr
}

export function (mutable r: &PtraceRegs).set_pc(pc: uint64) {
    r.psw.addr = pc
}

export function (mutable iov: &Iovec).set_len(length: integer) {
    iov.len = length as uint64
}

export function (mutable msghdr: &Msghdr).set_controllen(length: integer) {
    msghdr.controllen = length as uint64
}

export function (mutable msghdr: &Msghdr).set_iovlen(length: integer) {
    msghdr.iovlen = length as uint64
}

export function (mutable cmsg: &Cmsghdr).set_len(length: integer) {
    cmsg.len = length as uint64
}

export function (mutable rsa: &RawSockaddrNFCLLCP).set_service_name_len(length: integer) {
    rsa.service_name_len = length as uint64
}

//x:linkname mmap_inner cmd/vendor/golang.org/x/sys/unix.mmap
// Linux on s390x uses the old mmap interface, which requires arguments to be passed in a struct.
// mmap2 also requires arguments to be passed in a struct; it is currently not exposed in <asm/unistd.h>.
function mmap_inner(addr: uintptr, length: uintptr, prot: integer, flags: integer, fd: integer, offset: int64) -> (uintptr, Error) {
    let mutable xaddr: uintptr = 0
    let mutable err: Error = nil
    let mutable mmap_args = ([uintptr; 6]) { addr, length, prot as uintptr, flags as uintptr, fd as uintptr, offset as uintptr }
    let (r0, _, e1) = syscall(SYS_MMAP, (&mmap_args[0]) as unsafe::Pointer as uintptr, 0, 0)
    xaddr = r0 as uintptr
    if e1 != 0 {
        err = errno_err(e1)
    }
    return (xaddr, err)
}

// see linux/net.h
const NET_SOCKET = 1

const NET_BIND = 2

const NET_CONNECT = 3

const NET_LISTEN = 4

const NET_ACCEPT = 5

const NET_GET_SOCK_NAME = 6

const NET_GET_PEER_NAME = 7

const NET_SOCKET_PAIR = 8

const NET_SEND = 9

const NET_RECV = 10

const NET_SEND_TO = 11

const NET_RECV_FROM = 12

const NET_SHUTDOWN = 13

const NET_SET_SOCK_OPT = 14

const NET_GET_SOCK_OPT = 15

const NET_SEND_MSG = 16

const NET_RECV_MSG = 17

const NET_ACCEPT4 = 18

const NET_RECV_M_MSG = 19

const NET_SEND_M_MSG = 20

//x:linkname accept4_inner cmd/vendor/golang.org/x/sys/unix.accept4
function accept4_inner(s: integer, rsa: &RawSockaddrAny, addrlen: &Socklen, flags: integer) -> (integer, Error) {
    let mutable args = ([uintptr; 4]) { s as uintptr, rsa as unsafe::Pointer as uintptr, addrlen as unsafe::Pointer as uintptr, flags as uintptr }
    let (fd, _, err) = syscall(SYS_SOCKETCALL, NET_ACCEPT4, (&args) as unsafe::Pointer as uintptr, 0)
    if err != 0 {
        return (0, err)
    }
    return (fd as integer, nil)
}

//x:linkname getsockname_inner cmd/vendor/golang.org/x/sys/unix.getsockname
function getsockname_inner(s: integer, rsa: &RawSockaddrAny, addrlen: &Socklen) -> Error {
    let mutable args = ([uintptr; 3]) { s as uintptr, rsa as unsafe::Pointer as uintptr, addrlen as unsafe::Pointer as uintptr }
    let (_, _, err) = raw_syscall(SYS_SOCKETCALL, NET_GET_SOCK_NAME, (&args) as unsafe::Pointer as uintptr, 0)
    if err != 0 {
        return err
    }
    return nil
}

//x:linkname getpeername_inner cmd/vendor/golang.org/x/sys/unix.getpeername
function getpeername_inner(s: integer, rsa: &RawSockaddrAny, addrlen: &Socklen) -> Error {
    let mutable args = ([uintptr; 3]) { s as uintptr, rsa as unsafe::Pointer as uintptr, addrlen as unsafe::Pointer as uintptr }
    let (_, _, err) = raw_syscall(SYS_SOCKETCALL, NET_GET_PEER_NAME, (&args) as unsafe::Pointer as uintptr, 0)
    if err != 0 {
        return err
    }
    return nil
}

//x:linkname socketpair_inner cmd/vendor/golang.org/x/sys/unix.socketpair
function socketpair_inner(domain: integer, typ: integer, flags: integer, fd: &[int32; 2]) -> Error {
    let mutable args = ([uintptr; 4]) { domain as uintptr, typ as uintptr, flags as uintptr, fd as unsafe::Pointer as uintptr }
    let (_, _, err) = raw_syscall(SYS_SOCKETCALL, NET_SOCKET_PAIR, (&args) as unsafe::Pointer as uintptr, 0)
    if err != 0 {
        return err
    }
    return nil
}

//x:linkname bind_inner cmd/vendor/golang.org/x/sys/unix.bind
function bind_inner(s: integer, addr: unsafe::Pointer, addrlen: Socklen) -> Error {
    let mutable args = ([uintptr; 3]) { s as uintptr, addr as uintptr, addrlen as uintptr }
    let (_, _, err) = syscall(SYS_SOCKETCALL, NET_BIND, (&args) as unsafe::Pointer as uintptr, 0)
    if err != 0 {
        return err
    }
    return nil
}

//x:linkname connect_inner cmd/vendor/golang.org/x/sys/unix.connect
function connect_inner(s: integer, addr: unsafe::Pointer, addrlen: Socklen) -> Error {
    let mutable args = ([uintptr; 3]) { s as uintptr, addr as uintptr, addrlen as uintptr }
    let (_, _, err) = syscall(SYS_SOCKETCALL, NET_CONNECT, (&args) as unsafe::Pointer as uintptr, 0)
    if err != 0 {
        return err
    }
    return nil
}

//x:linkname socket_inner cmd/vendor/golang.org/x/sys/unix.socket
function socket_inner(domain: integer, typ: integer, proto: integer) -> (integer, Error) {
    let mutable args = ([uintptr; 3]) { domain as uintptr, typ as uintptr, proto as uintptr }
    let (fd, _, err) = raw_syscall(SYS_SOCKETCALL, NET_SOCKET, (&args) as unsafe::Pointer as uintptr, 0)
    if err != 0 {
        return (0, err)
    }
    return (fd as integer, nil)
}

function getsockopt(s: integer, level: integer, name: integer, val: unsafe::Pointer, vallen: &Socklen) -> Error {
    let mutable args = ([uintptr; 5]) { s as uintptr, level as uintptr, name as uintptr, val as uintptr, vallen as unsafe::Pointer as uintptr }
    let (_, _, err) = syscall(SYS_SOCKETCALL, NET_GET_SOCK_OPT, (&args) as unsafe::Pointer as uintptr, 0)
    if err != 0 {
        return err
    }
    return nil
}

function setsockopt(s: integer, level: integer, name: integer, val: unsafe::Pointer, vallen: uintptr) -> Error {
    let mutable args = ([uintptr; 5]) { s as uintptr, level as uintptr, name as uintptr, val as uintptr, vallen }
    let (_, _, err) = syscall(SYS_SOCKETCALL, NET_SET_SOCK_OPT, (&args) as unsafe::Pointer as uintptr, 0)
    if err != 0 {
        return err
    }
    return nil
}

//x:linkname recvfrom_inner cmd/vendor/golang.org/x/sys/unix.recvfrom
function recvfrom_inner(s: integer, mutable p: [byte], flags: integer, from: &RawSockaddrAny, fromlen: &Socklen) -> (integer, Error) {
    let mutable base: uintptr = 0
    if p.length() > 0 {
        base = (&p[0]) as unsafe::Pointer as uintptr
    }
    let mutable args = ([uintptr; 6]) { s as uintptr, base, p.length() as uintptr, flags as uintptr, from as unsafe::Pointer as uintptr, fromlen as unsafe::Pointer as uintptr }
    let (n, _, err) = syscall(SYS_SOCKETCALL, NET_RECV_FROM, (&args) as unsafe::Pointer as uintptr, 0)
    if err != 0 {
        return (0, err)
    }
    return (n as integer, nil)
}

//x:linkname sendto_inner cmd/vendor/golang.org/x/sys/unix.sendto
function sendto_inner(s: integer, mutable p: [byte], flags: integer, to: unsafe::Pointer, addrlen: Socklen) -> Error {
    let mutable base: uintptr = 0
    if p.length() > 0 {
        base = (&p[0]) as unsafe::Pointer as uintptr
    }
    let mutable args = ([uintptr; 6]) { s as uintptr, base, p.length() as uintptr, flags as uintptr, to as uintptr, addrlen as uintptr }
    let (_, _, err) = syscall(SYS_SOCKETCALL, NET_SEND_TO, (&args) as unsafe::Pointer as uintptr, 0)
    if err != 0 {
        return err
    }
    return nil
}

//x:linkname recvmsg_inner cmd/vendor/golang.org/x/sys/unix.recvmsg
function recvmsg_inner(s: integer, msg: &Msghdr, flags: integer) -> (integer, Error) {
    let mutable args = ([uintptr; 3]) { s as uintptr, msg as unsafe::Pointer as uintptr, flags as uintptr }
    let (n, _, err) = syscall(SYS_SOCKETCALL, NET_RECV_MSG, (&args) as unsafe::Pointer as uintptr, 0)
    if err != 0 {
        return (0, err)
    }
    return (n as integer, nil)
}

//x:linkname sendmsg_inner cmd/vendor/golang.org/x/sys/unix.sendmsg
function sendmsg_inner(s: integer, msg: &Msghdr, flags: integer) -> (integer, Error) {
    let mutable args = ([uintptr; 3]) { s as uintptr, msg as unsafe::Pointer as uintptr, flags as uintptr }
    let (n, _, err) = syscall(SYS_SOCKETCALL, NET_SEND_MSG, (&args) as unsafe::Pointer as uintptr, 0)
    if err != 0 {
        return (0, err)
    }
    return (n as integer, nil)
}

//x:linkname listen cmd/vendor/golang.org/x/sys/unix.Listen
export function listen(s: integer, n: integer) -> Error {
    let mutable args = ([uintptr; 2]) { s as uintptr, n as uintptr }
    let (_, _, err) = syscall(SYS_SOCKETCALL, NET_LISTEN, (&args) as unsafe::Pointer as uintptr, 0)
    if err != 0 {
        return err
    }
    return nil
}

//x:linkname shutdown cmd/vendor/golang.org/x/sys/unix.Shutdown
export function shutdown(s: integer, how: integer) -> Error {
    let mutable args = ([uintptr; 2]) { s as uintptr, how as uintptr }
    let (_, _, err) = syscall(SYS_SOCKETCALL, NET_SHUTDOWN, (&args) as unsafe::Pointer as uintptr, 0)
    if err != 0 {
        return err
    }
    return nil
}

//x:linkname kexec_file_load cmd/vendor/golang.org/x/sys/unix.KexecFileLoad
export function kexec_file_load(kernel_fd: integer, initrd_fd: integer, cmdline: string, flags: integer) -> Error {
    let mutable cmdline_len = cmdline.length()
    if cmdline_len > 0 {
        cmdline_len += 1
    }
    return kexec_file_load_inner(kernel_fd, initrd_fd, cmdline_len, cmdline, flags)
}
