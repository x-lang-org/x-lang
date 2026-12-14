// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build darwin || dragonfly || freebsd || netbsd || openbsd
// BSD system call wrappers shared by *BSD based systems
// including OS X (Darwin) and FreeBSD.  Like the other
// syscall_*.go files it is compiled as Go code but also
// used as input to mksyscall which parses the //sys
// lines and generates system call stubs.

// Translated from go1.27.5 src/syscall/syscall_bsd.go
module syscall

import runtime
import unsafe

export const IMPLEMENTS_GETWD = true

//go:linkname getwd syscall.Getwd
export function getwd() -> (string, Error) {
    let buf: [byte; PATH_MAX] = ([byte; 1024])::zero()
    let (_, err) = getcwd(buf[..])
    if err != nil {
        return ("", err)
    }
    let n = clen(buf[..])
    if n < 1 {
        return ("", EINVAL)
    }
    return (buf[..<n] as string, nil)
}

//go:linkname getgroups syscall.Getgroups
export function getgroups() -> ([integer], Error) {
    let mutable gids: [integer] = nil
    let mutable err: Error = nil
    let mutable n: integer = 0
    (n, err) = getgroups_inner(0, nil)
    if err != nil {
        return (nil, err)
    }
    if n == 0 {
        return (nil, nil)
    }
    if n < 0 or n > 1000 {
        return (nil, EINVAL)
    }
    let mutable a = ([Gid_t])::with_length(n)
    (n, err) = getgroups_inner(n, &a[0])
    if err != nil {
        return (nil, err)
    }
    gids = ([integer])::with_length(n)
    for (i, v) in a[0..<n] {
        gids[i] = v as integer
    }
    return (gids, err)
}

//go:linkname setgroups syscall.Setgroups
export function setgroups(gids: [integer]) -> Error {
    if gids.length() == 0 {
        return setgroups_inner(0, nil)
    }
    let mutable a = ([Gid_t])::with_length(gids.length())
    for (i, v) in gids {
        a[i] = v as Gid_t
    }
    return setgroups_inner(a.length(), &a[0])
}

//go:linkname read_dirent syscall.ReadDirent
export function read_dirent(fd: integer, buf: [byte]) -> (integer, Error) {
    let base = (&uint64::zero()) as unsafe::Pointer as &uintptr
    return getdirentries(fd, buf, base)
}

export type WaitStatus = uint32

const MASK = 0x7F

const CORE = 0x80

const SHIFT = 8

const EXITED = 0

const STOPPED = 0x7F

export function (w: WaitStatus).exited() -> boolean {
    return w & MASK == EXITED
}

export function (w: WaitStatus).exit_status() -> integer {
    if w & MASK != EXITED {
        return -1
    }
    return (w >> SHIFT) as integer
}

export function (w: WaitStatus).signaled() -> boolean {
    return w & MASK != STOPPED and w & MASK != 0
}

export function (w: WaitStatus).signal() -> Signal {
    let sig = (w & MASK) as Signal
    if sig == STOPPED or sig == 0 {
        return -1
    }
    return sig
}

export function (w: WaitStatus).core_dump() -> boolean {
    return w.signaled() and w & CORE != 0
}

export function (w: WaitStatus).stopped() -> boolean {
    return w & MASK == STOPPED and (w >> SHIFT) as Signal != SIGSTOP
}

export function (w: WaitStatus).continued() -> boolean {
    return w & MASK == STOPPED and (w >> SHIFT) as Signal == SIGSTOP
}

export function (w: WaitStatus).stop_signal() -> Signal {
    if not w.stopped() {
        return -1
    }
    return ((w >> SHIFT) as Signal) & 0xFF
}

export function (w: WaitStatus).trap_cause() -> integer {
    return -1
}

//go:linkname wait4 syscall.Wait4
export function wait4(pid: integer, mutable wstatus: &WaitStatus, options: integer, rusage: &Rusage) -> (integer, Error) {
    let mutable wpid: integer = 0
    let mutable err: Error = nil
    let mutable status: C_int = 0
    (wpid, err) = wait4_inner(pid, &status, options, rusage)
    if wstatus != nil {
        *wstatus = status as WaitStatus
    }
    return (wpid, err)
}

function (mutable sa: &SockaddrInet4).sockaddr() -> (unsafe::Pointer, Socklen, Error) {
    if sa.port < 0 or sa.port > 0xFFFF {
        return (nil, 0, EINVAL)
    }
    sa.raw.len = SIZEOF_SOCKADDR_INET4
    sa.raw.family = AF_INET
    let mutable p = (&sa.raw.port) as unsafe::Pointer as &[byte; 2]
    p[0] = (sa.port >> 8) as byte
    p[1] = sa.port as byte
    sa.raw.addr = sa.addr
    return ((&sa.raw) as unsafe::Pointer, sa.raw.len as Socklen, nil)
}

function (mutable sa: &SockaddrInet6).sockaddr() -> (unsafe::Pointer, Socklen, Error) {
    if sa.port < 0 or sa.port > 0xFFFF {
        return (nil, 0, EINVAL)
    }
    sa.raw.len = SIZEOF_SOCKADDR_INET6
    sa.raw.family = AF_INET6
    let mutable p = (&sa.raw.port) as unsafe::Pointer as &[byte; 2]
    p[0] = (sa.port >> 8) as byte
    p[1] = sa.port as byte
    sa.raw.scope_id = sa.zone_id
    sa.raw.addr = sa.addr
    return ((&sa.raw) as unsafe::Pointer, sa.raw.len as Socklen, nil)
}

function (mutable sa: &SockaddrUnix).sockaddr() -> (unsafe::Pointer, Socklen, Error) {
    let name = sa.name
    let n = name.length()
    if n >= sa.raw.path.length() or n == 0 {
        return (nil, 0, EINVAL)
    }
    sa.raw.len = (3 + n) as byte
    sa.raw.family = AF_UNIX
    {
        let mutable i = 0
        while i < n {
            sa.raw.path[i] = name[i] as int8
            i += 1
        }
    }
    return ((&sa.raw) as unsafe::Pointer, sa.raw.len as Socklen, nil)
}

function (mutable sa: &SockaddrDatalink).sockaddr() -> (unsafe::Pointer, Socklen, Error) {
    if sa.index == 0 {
        return (nil, 0, EINVAL)
    }
    sa.raw.len = sa.len
    sa.raw.family = AF_LINK
    sa.raw.index = sa.index
    sa.raw.type = sa.type
    sa.raw.nlen = sa.nlen
    sa.raw.alen = sa.alen
    sa.raw.slen = sa.slen
    sa.raw.data = sa.data
    return ((&sa.raw) as unsafe::Pointer, SIZEOF_SOCKADDR_DATALINK, nil)
}

//go:linkname any_to_sockaddr syscall.anyToSockaddr
function any_to_sockaddr(rsa: &RawSockaddrAny) -> (Sockaddr, Error) {
    when rsa.addr.family is {
        AF_LINK => {
            let pp = rsa as unsafe::Pointer as &RawSockaddrDatalink
            let mutable sa = &SockaddrDatalink {}
            sa.len = pp.len
            sa.family = pp.family
            sa.index = pp.index
            sa.type = pp.type
            sa.nlen = pp.nlen
            sa.alen = pp.alen
            sa.slen = pp.slen
            sa.data = pp.data
            return (sa, nil)
        }
        AF_UNIX => {
            let mutable pp = rsa as unsafe::Pointer as &RawSockaddrUnix
            if pp.len < 2 or pp.len > SIZEOF_SOCKADDR_UNIX {
                return (nil, EINVAL)
            }
            let mutable sa = &SockaddrUnix {}
            let mutable n = (pp.len as integer) - 2
            {
                let mutable i = 0
                while i < n {
                    if pp.path[i] == 0 {
                        n = i
                        break
                    }
                    i += 1
                }
            }
            sa.name = unsafe::slice((&pp.path[0]) as unsafe::Pointer as &byte, n) as string
            return (sa, nil)
        }
        AF_INET => {
            let mutable pp = rsa as unsafe::Pointer as &RawSockaddrInet4
            let mutable sa = &SockaddrInet4 {}
            let p = (&pp.port) as unsafe::Pointer as &[byte; 2]
            sa.port = ((p[0] as integer) << 8) + (p[1] as integer)
            sa.addr = pp.addr
            return (sa, nil)
        }
        AF_INET6 => {
            let mutable pp = rsa as unsafe::Pointer as &RawSockaddrInet6
            let mutable sa = &SockaddrInet6 {}
            let p = (&pp.port) as unsafe::Pointer as &[byte; 2]
            sa.port = ((p[0] as integer) << 8) + (p[1] as integer)
            sa.zone_id = pp.scope_id
            sa.addr = pp.addr
            return (sa, nil)
        }
    }
    return (nil, EAFNOSUPPORT)
}

//go:linkname accept syscall.Accept
export function accept(fd: integer) -> (integer, Sockaddr, Error) {
    let mutable nfd: integer = 0
    let mutable sa: Sockaddr = nil
    let mutable err: Error = nil
    let mutable rsa = RawSockaddrAny {}
    let mutable len: Socklen = SIZEOF_SOCKADDR_ANY
    (nfd, err) = accept_inner(fd, &rsa, &len)
    if err != nil {
        return (nfd, sa, err)
    }
    if (runtime::GOOS == "darwin" or runtime::GOOS == "ios") and len == 0 {
        close(nfd)
        return (0, nil, ECONNABORTED)
    }
    (sa, err) = any_to_sockaddr(&rsa)
    if err != nil {
        close(nfd)
        nfd = 0
    }
    return (nfd, sa, err)
}

//go:linkname getsockname syscall.Getsockname
export function getsockname(fd: integer) -> (Sockaddr, Error) {
    let sa: Sockaddr = nil
    let mutable err: Error = nil
    let mutable rsa = RawSockaddrAny {}
    let mutable len: Socklen = SIZEOF_SOCKADDR_ANY
    {
        err = getsockname_inner(fd, &rsa, &len)
        if err != nil {
            return (sa, err)
        }
    }
    if runtime::GOOS == "dragonfly" and rsa.addr.family == AF_UNSPEC and rsa.addr.len == 0 {
        rsa.addr.family = AF_UNIX
        rsa.addr.len = SIZEOF_SOCKADDR_UNIX
    }
    return any_to_sockaddr(&rsa)
}

//go:linkname getsockopt_byte syscall.GetsockoptByte
export function getsockopt_byte(fd: integer, level: integer, opt: integer) -> (byte, Error) {
    let mutable err: Error = nil
    let mutable n: byte = 0
    let mutable vallen = 1 as Socklen
    err = getsockopt(fd, level, opt, (&n) as unsafe::Pointer, &vallen)
    return (n, err)
}

//go:linkname getsockopt_inet4_addr syscall.GetsockoptInet4Addr
export function getsockopt_inet4_addr(fd: integer, level: integer, opt: integer) -> ([byte; 4], Error) {
    let mutable value: [byte; 4] = ([byte; 4])::zero()
    let mutable err: Error = nil
    let mutable vallen = 4 as Socklen
    err = getsockopt(fd, level, opt, (&value[0]) as unsafe::Pointer, &vallen)
    return (value, err)
}

//go:linkname getsockopt_ip_mreq syscall.GetsockoptIPMreq
export function getsockopt_ip_mreq(fd: integer, level: integer, opt: integer) -> (&IPMreq, Error) {
    let mutable value = IPMreq {}
    let mutable vallen = SIZEOF_IP_MREQ as Socklen
    let err = getsockopt(fd, level, opt, (&value) as unsafe::Pointer, &vallen)
    return (&value, err)
}

//go:linkname getsockopt_i_pv6_mreq syscall.GetsockoptIPv6Mreq
export function getsockopt_i_pv6_mreq(fd: integer, level: integer, opt: integer) -> (&IPv6Mreq, Error) {
    let mutable value = IPv6Mreq {}
    let mutable vallen = SIZEOF_I_PV6_MREQ as Socklen
    let err = getsockopt(fd, level, opt, (&value) as unsafe::Pointer, &vallen)
    return (&value, err)
}

//go:linkname getsockopt_i_pv6_mtu_info syscall.GetsockoptIPv6MTUInfo
export function getsockopt_i_pv6_mtu_info(fd: integer, level: integer, opt: integer) -> (&IPv6MTUInfo, Error) {
    let mutable value = IPv6MTUInfo {}
    let mutable vallen = SIZEOF_I_PV6_MTU_INFO as Socklen
    let err = getsockopt(fd, level, opt, (&value) as unsafe::Pointer, &vallen)
    return (&value, err)
}

//go:linkname getsockopt_icm_pv6_filter syscall.GetsockoptICMPv6Filter
export function getsockopt_icm_pv6_filter(fd: integer, level: integer, opt: integer) -> (&ICMPv6Filter, Error) {
    let mutable value = ICMPv6Filter {}
    let mutable vallen = SIZEOF_ICM_PV6_FILTER as Socklen
    let err = getsockopt(fd, level, opt, (&value) as unsafe::Pointer, &vallen)
    return (&value, err)
}

//go:linkname recvmsg_raw syscall.recvmsgRaw
function recvmsg_raw(fd: integer, mutable p: [byte], mutable oob: [byte], flags: integer, rsa: &RawSockaddrAny) -> (integer, integer, integer, Error) {
    let mutable n: integer = 0
    let mutable oobn: integer = 0
    let mutable recvflags: integer = 0
    let mutable err: Error = nil
    let mutable msg = Msghdr {}
    msg.name = rsa as unsafe::Pointer as &byte
    msg.namelen = SIZEOF_SOCKADDR_ANY as uint32
    let mutable iov = Iovec {}
    if p.length() > 0 {
        iov.base = &p[0]
        iov.set_len(p.length())
    }
    let mutable dummy: byte = 0
    if oob.length() > 0 {
        if p.length() == 0 {
            iov.base = &dummy
            iov.set_len(1)
        }
        msg.control = &oob[0]
        msg.set_controllen(oob.length())
    }
    msg.iov = &iov
    msg.iovlen = 1
    {
        (n, err) = recvmsg_inner(fd, &msg, flags)
        if err != nil {
            return (n, oobn, recvflags, err)
        }
    }
    oobn = msg.controllen as integer
    recvflags = msg.flags as integer
    return (n, oobn, recvflags, err)
}

//go:linkname sendmsg_n_inner syscall.sendmsgN
function sendmsg_n_inner(fd: integer, mutable p: [byte], mutable oob: [byte], ptr: unsafe::Pointer, salen: Socklen, flags: integer) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    let mutable msg = Msghdr {}
    msg.name = ptr as &byte
    msg.namelen = salen as uint32
    let mutable iov = Iovec {}
    if p.length() > 0 {
        iov.base = &p[0]
        iov.set_len(p.length())
    }
    let mutable dummy: byte = 0
    if oob.length() > 0 {
        if p.length() == 0 {
            iov.base = &dummy
            iov.set_len(1)
        }
        msg.control = &oob[0]
        msg.set_controllen(oob.length())
    }
    msg.iov = &iov
    msg.iovlen = 1
    {
        (n, err) = sendmsg_inner(fd, &msg, flags)
        if err != nil {
            return (0, err)
        }
    }
    if oob.length() > 0 and p.length() == 0 {
        n = 0
    }
    return (n, nil)
}

//go:linkname kevent syscall.Kevent
export function kevent(kq: integer, mutable changes: [Kevent_t], mutable events: [Kevent_t], timeout: &Timespec) -> (integer, Error) {
    let mutable change: unsafe::Pointer = nil
    let mutable event: unsafe::Pointer = nil
    if changes.length() > 0 {
        change = (&changes[0]) as unsafe::Pointer
    }
    if events.length() > 0 {
        event = (&events[0]) as unsafe::Pointer
    }
    return kevent_inner(kq, change, changes.length(), event, events.length(), timeout)
}

//go:linkname sysctl syscall.Sysctl
export function sysctl(name: string) -> (string, Error) {
    let mutable err: Error = nil
    let mutable mib: [C_int] = nil
    (mib, err) = nametomib(name)
    if err != nil {
        return ("", err)
    }
    let mutable n = 0 as uintptr
    {
        err = sysctl_inner(mib, nil, &n, nil, 0)
        if err != nil {
            return ("", err)
        }
    }
    if n == 0 {
        return ("", nil)
    }
    let mutable buf = ([byte])::with_length(n)
    {
        err = sysctl_inner(mib, &buf[0], &n, nil, 0)
        if err != nil {
            return ("", err)
        }
    }
    if n > 0 and buf[n - 1] == '\x00' {
        n -= 1
    }
    return (buf[0..<n] as string, nil)
}

//go:linkname sysctl_uint32 syscall.SysctlUint32
export function sysctl_uint32(name: string) -> (uint32, Error) {
    let mutable err: Error = nil
    let mutable mib: [C_int] = nil
    (mib, err) = nametomib(name)
    if err != nil {
        return (0, err)
    }
    let mutable n = 4 as uintptr
    let mutable buf = ([byte])::with_length(4)
    {
        err = sysctl_inner(mib, &buf[0], &n, nil, 0)
        if err != nil {
            return (0, err)
        }
    }
    if n != 4 {
        return (0, EIO)
    }
    return (*((&buf[0]) as unsafe::Pointer as &uint32), nil)
}

//go:linkname utimes syscall.Utimes
export function utimes(path: string, mutable tv: [Timeval]) -> Error {
    if tv.length() != 2 {
        return EINVAL
    }
    return utimes_inner(path, (&tv[0]) as unsafe::Pointer as &[Timeval; 2])
}

//go:linkname utimes_nano syscall.UtimesNano
export function utimes_nano(path: string, mutable ts: [Timespec]) -> Error {
    if ts.length() != 2 {
        return EINVAL
    }
    let err = utimensat(AT_FDCWD, path, (&ts[0]) as unsafe::Pointer as &[Timespec; 2], 0)
    if err != ENOSYS {
        return err
    }
    let mutable tv = ([Timeval; 2]) { nsec_to_timeval(timespec_to_nsec(ts[0])), nsec_to_timeval(timespec_to_nsec(ts[1])) }
    return utimes_inner(path, (&tv[0]) as unsafe::Pointer as &[Timeval; 2])
}

//go:linkname futimes syscall.Futimes
export function futimes(fd: integer, mutable tv: [Timeval]) -> Error {
    if tv.length() != 2 {
        return EINVAL
    }
    return futimes_inner(fd, (&tv[0]) as unsafe::Pointer as &[Timeval; 2])
}

let mutable mapper = &Mmapper { active: ({&byte: [byte]})::new(), mmap_field: mmap_inner, munmap_field: munmap_inner }

//go:linkname mmap syscall.Mmap
export function mmap(fd: integer, offset: int64, length: integer, prot: integer, flags: integer) -> ([byte], Error) {
    return mapper.mmap(fd, offset, length, prot, flags)
}

//go:linkname munmap syscall.Munmap
export function munmap(b: [byte]) -> Error {
    return mapper.munmap(b)
}
