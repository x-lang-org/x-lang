// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build darwin || dragonfly || freebsd || netbsd || openbsd
// BSD system call wrappers shared by *BSD based systems
// including OS X (Darwin) and FreeBSD.  Like the other
// syscall_*.go files it is compiled as Go code but also
// used as input to mksyscall which parses the //sys
// lines and generates system call stubs.

// X 0.0.1 — src/cmd/vendor/golang.org/x/sys/unix/syscall_bsd.x
module unix

import runtime
import syscall as syscall_pkg
import unsafe

export const IMPLEMENTS_GETWD = true

//x:linkname getwd cmd/vendor/golang.org/x/sys/unix.Getwd
export function getwd() -> (string, Error) {
    let buf: [byte; PATH_MAX] = ([byte; 1024])::zero()
    let (_, err) = getcwd(buf[0..])
    if err != nil {
        return ("", err)
    }
    let n = clen(buf[..])
    if n < 1 {
        return ("", EINVAL)
    }
    return (buf[..<n] as string, nil)
}

//x:linkname getgroups cmd/vendor/golang.org/x/sys/unix.Getgroups
export function getgroups() -> ([integer], Error) {
    let mutable gids: [integer] = nil
    let mutable err: Error = nil
    let (mutable n, _re_0_1) = getgroups_inner(0, nil)
    err = _re_0_1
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

//x:linkname setgroups cmd/vendor/golang.org/x/sys/unix.Setgroups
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

export type WaitStatus = uint32

const MASK = 0x7F

const CORE = 0x80

const SHIFT = 8

const EXITED = 0

const KILLED = 9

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

export function (w: WaitStatus).signal() -> syscall_pkg::Signal {
    let sig = (w & MASK) as syscall_pkg::Signal
    if sig == STOPPED or sig == 0 {
        return -1
    }
    return sig
}

export function (w: WaitStatus).core_dump() -> boolean {
    return w.signaled() and w & CORE != 0
}

export function (w: WaitStatus).stopped() -> boolean {
    return w & MASK == STOPPED and (w >> SHIFT) as syscall_pkg::Signal != SIGSTOP
}

export function (w: WaitStatus).killed() -> boolean {
    return w & MASK == KILLED and (w >> SHIFT) as syscall_pkg::Signal != SIGKILL
}

export function (w: WaitStatus).continued() -> boolean {
    return w & MASK == STOPPED and (w >> SHIFT) as syscall_pkg::Signal == SIGSTOP
}

export function (w: WaitStatus).stop_signal() -> syscall_pkg::Signal {
    if not w.stopped() {
        return -1
    }
    return ((w >> SHIFT) as syscall_pkg::Signal) & 0xFF
}

export function (w: WaitStatus).trap_cause() -> integer {
    return -1
}

//x:linkname wait4 cmd/vendor/golang.org/x/sys/unix.Wait4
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

//x:linkname any_to_sockaddr cmd/vendor/golang.org/x/sys/unix.anyToSockaddr
function any_to_sockaddr(fd: integer, rsa: &RawSockaddrAny) -> (Sockaddr, Error) {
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
    return any_to_sockaddr_goos(fd, rsa)
}

//x:linkname accept cmd/vendor/golang.org/x/sys/unix.Accept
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
    (sa, err) = any_to_sockaddr(fd, &rsa)
    if err != nil {
        close(nfd)
        nfd = 0
    }
    return (nfd, sa, err)
}

//x:linkname getsockname cmd/vendor/golang.org/x/sys/unix.Getsockname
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
    return any_to_sockaddr(fd, &rsa)
}

//x:linkname getsockopt_string cmd/vendor/golang.org/x/sys/unix.GetsockoptString
// getsockopt_string returns the string value of the socket option opt for the
// socket associated with fd at the given socket level.
export function getsockopt_string(fd: integer, level: integer, opt: integer) -> (string, Error) {
    let mutable buf = ([byte])::with_length(256)
    let mutable vallen = buf.length() as Socklen
    let err = getsockopt(fd, level, opt, (&buf[0]) as unsafe::Pointer, &vallen)
    if err != nil {
        return ("", err)
    }
    return (byte_slice_to_string(buf[..<vallen]), nil)
}

//x:linkname recvmsg_raw cmd/vendor/golang.org/x/sys/unix.recvmsgRaw
function recvmsg_raw(fd: integer, mutable iov: [Iovec], mutable oob: [byte], flags: integer, rsa: &RawSockaddrAny) -> (integer, integer, integer, Error) {
    let mutable n: integer = 0
    let mutable oobn: integer = 0
    let mutable recvflags: integer = 0
    let mutable err: Error = nil
    let mutable msg = Msghdr {}
    msg.name = rsa as unsafe::Pointer as &byte
    msg.namelen = SIZEOF_SOCKADDR_ANY as uint32
    let mutable dummy: byte = 0
    if oob.length() > 0 {
        if empty_iovecs(iov) {
            let mutable iova: [Iovec; 1] = ([Iovec; 1])::zero()
            iova[0].base = &dummy
            iova[0].set_len(1)
            iov = iova[..]
        }
        msg.control = (&oob[0]) as unsafe::Pointer as &byte
        msg.set_controllen(oob.length())
    }
    if iov.length() > 0 {
        msg.iov = &iov[0]
        msg.set_iovlen(iov.length())
    }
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

//x:linkname sendmsg_n_inner cmd/vendor/golang.org/x/sys/unix.sendmsgN
function sendmsg_n_inner(fd: integer, mutable iov: [Iovec], mutable oob: [byte], ptr: unsafe::Pointer, salen: Socklen, flags: integer) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    let mutable msg = Msghdr {}
    msg.name = ptr as unsafe::Pointer as &byte
    msg.namelen = salen as uint32
    let mutable dummy: byte = 0
    let mutable empty: boolean = false
    if oob.length() > 0 {
        empty = empty_iovecs(iov)
        if empty {
            let mutable iova: [Iovec; 1] = ([Iovec; 1])::zero()
            iova[0].base = &dummy
            iova[0].set_len(1)
            iov = iova[..]
        }
        msg.control = (&oob[0]) as unsafe::Pointer as &byte
        msg.set_controllen(oob.length())
    }
    if iov.length() > 0 {
        msg.iov = &iov[0]
        msg.set_iovlen(iov.length())
    }
    {
        (n, err) = sendmsg_inner(fd, &msg, flags)
        if err != nil {
            return (0, err)
        }
    }
    if oob.length() > 0 and empty {
        n = 0
    }
    return (n, nil)
}

//x:linkname kevent cmd/vendor/golang.org/x/sys/unix.Kevent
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

// sysctlmib translates name to mib number and appends any additional args.
function sysctlmib(name: string, args: [integer]...) -> ([C_int], Error) {
    let (mutable mib, err) = nametomib(name)
    if err != nil {
        return (nil, err)
    }
    for a in args {
        mib = mib.appending(a as C_int)
    }
    return (mib, nil)
}

//x:linkname sysctl cmd/vendor/golang.org/x/sys/unix.Sysctl
export function sysctl(name: string) -> (string, Error) {
    return sysctl_args(name)
}

//x:linkname sysctl_args cmd/vendor/golang.org/x/sys/unix.SysctlArgs
export function sysctl_args(name: string, args: [integer]...) -> (string, Error) {
    let (buf, err) = sysctl_raw(name, args...)
    if err != nil {
        return ("", err)
    }
    let mutable n = buf.length()
    if n > 0 and buf[n - 1] == '\x00' {
        n -= 1
    }
    return (buf[0..<n] as string, nil)
}

//x:linkname sysctl_uint32 cmd/vendor/golang.org/x/sys/unix.SysctlUint32
export function sysctl_uint32(name: string) -> (uint32, Error) {
    return sysctl_uint32_args(name)
}

//x:linkname sysctl_uint32_args cmd/vendor/golang.org/x/sys/unix.SysctlUint32Args
export function sysctl_uint32_args(name: string, args: [integer]...) -> (uint32, Error) {
    let (mib, err) = sysctlmib(name, args...)
    if err != nil {
        return (0, err)
    }
    let mutable n = 4 as uintptr
    let mutable buf = ([byte])::with_length(4)
    {
        let err = sysctl_inner(mib, &buf[0], &n, nil, 0)
        if err != nil {
            return (0, err)
        }
    }
    if n != 4 {
        return (0, EIO)
    }
    return (*((&buf[0]) as unsafe::Pointer as &uint32), nil)
}

//x:linkname sysctl_uint64 cmd/vendor/golang.org/x/sys/unix.SysctlUint64
export function sysctl_uint64(name: string, args: [integer]...) -> (uint64, Error) {
    let (mib, err) = sysctlmib(name, args...)
    if err != nil {
        return (0, err)
    }
    let mutable n = 8 as uintptr
    let mutable buf = ([byte])::with_length(8)
    {
        let err = sysctl_inner(mib, &buf[0], &n, nil, 0)
        if err != nil {
            return (0, err)
        }
    }
    if n != 8 {
        return (0, EIO)
    }
    return (*((&buf[0]) as unsafe::Pointer as &uint64), nil)
}

//x:linkname sysctl_raw cmd/vendor/golang.org/x/sys/unix.SysctlRaw
export function sysctl_raw(name: string, args: [integer]...) -> ([byte], Error) {
    let (mib, err) = sysctlmib(name, args...)
    if err != nil {
        return (nil, err)
    }
    let mutable n = 0 as uintptr
    {
        let err = sysctl_inner(mib, nil, &n, nil, 0)
        if err != nil {
            return (nil, err)
        }
    }
    if n == 0 {
        return (nil, nil)
    }
    let mutable buf = ([byte])::with_length(n)
    {
        let err = sysctl_inner(mib, &buf[0], &n, nil, 0)
        if err != nil {
            return (nil, err)
        }
    }
    return (buf[..<n], nil)
}

//x:linkname sysctl_clockinfo cmd/vendor/golang.org/x/sys/unix.SysctlClockinfo
export function sysctl_clockinfo(name: string) -> (&Clockinfo, Error) {
    let (mib, err) = sysctlmib(name)
    if err != nil {
        return (nil, err)
    }
    let mutable n = SIZEOF_CLOCKINFO as uintptr
    let mutable ci = Clockinfo {}
    {
        let err = sysctl_inner(mib, (&ci) as unsafe::Pointer as &byte, &n, nil, 0)
        if err != nil {
            return (nil, err)
        }
    }
    if n != SIZEOF_CLOCKINFO {
        return (nil, EIO)
    }
    return (&ci, nil)
}

//x:linkname sysctl_timeval cmd/vendor/golang.org/x/sys/unix.SysctlTimeval
export function sysctl_timeval(name: string) -> (&Timeval, Error) {
    let (mib, err) = sysctlmib(name)
    if err != nil {
        return (nil, err)
    }
    let mutable tv = Timeval {}
    let mutable n = unsafe::sizeof(tv) as uintptr
    {
        let err = sysctl_inner(mib, (&tv) as unsafe::Pointer as &byte, &n, nil, 0)
        if err != nil {
            return (nil, err)
        }
    }
    if n != unsafe::sizeof(tv) {
        return (nil, EIO)
    }
    return (&tv, nil)
}

//x:linkname utimes cmd/vendor/golang.org/x/sys/unix.Utimes
export function utimes(path: string, mutable tv: [Timeval]) -> Error {
    if tv == nil {
        return utimes_inner(path, nil)
    }
    if tv.length() != 2 {
        return EINVAL
    }
    return utimes_inner(path, (&tv[0]) as unsafe::Pointer as &[Timeval; 2])
}

//x:linkname utimes_nano cmd/vendor/golang.org/x/sys/unix.UtimesNano
export function utimes_nano(path: string, mutable ts: [Timespec]) -> Error {
    if ts == nil {
        let err = utimensat(AT_FDCWD, path, nil, 0)
        if err != ENOSYS {
            return err
        }
        return utimes_inner(path, nil)
    }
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

//x:linkname utimes_nano_at cmd/vendor/golang.org/x/sys/unix.UtimesNanoAt
export function utimes_nano_at(dirfd: integer, path: string, mutable ts: [Timespec], flags: integer) -> Error {
    if ts == nil {
        return utimensat(dirfd, path, nil, flags)
    }
    if ts.length() != 2 {
        return EINVAL
    }
    return utimensat(dirfd, path, (&ts[0]) as unsafe::Pointer as &[Timespec; 2], flags)
}

//x:linkname futimes cmd/vendor/golang.org/x/sys/unix.Futimes
export function futimes(fd: integer, mutable tv: [Timeval]) -> Error {
    if tv == nil {
        return futimes_inner(fd, nil)
    }
    if tv.length() != 2 {
        return EINVAL
    }
    return futimes_inner(fd, (&tv[0]) as unsafe::Pointer as &[Timeval; 2])
}

//x:linkname poll cmd/vendor/golang.org/x/sys/unix.Poll
export function poll(mutable fds: [PollFd], timeout: integer) -> (integer, Error) {
    if fds.length() == 0 {
        return poll_inner(nil, 0, timeout)
    }
    return poll_inner(&fds[0], fds.length(), timeout)
}
