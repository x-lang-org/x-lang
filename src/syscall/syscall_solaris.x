// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Solaris system calls.
// This file is compiled as ordinary Go code,
// but it is also input to mksyscall,
// which parses the //sys lines and generates system call stubs.
// Note that sometimes we use a lowercase //sys name and wrap
// it in our own nicer implementation, either here or in
// syscall_solaris.go or syscall_unix.go.

// Translated from go1.27.5 src/syscall/syscall_solaris.go
module syscall

import unsafe

const F_DUP2_FD_CLOEXEC_inner = F_DUP2_FD_CLOEXEC

//go:linkname syscall syscall.Syscall
export extern function syscall(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr, Errno)

//go:linkname syscall6 syscall.Syscall6
export extern function syscall6(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, Errno)

//go:linkname raw_syscall syscall.RawSyscall
export extern function raw_syscall(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr, Errno)

//go:linkname raw_syscall6 syscall.RawSyscall6
export extern function raw_syscall6(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, Errno)

// Implemented in asm_solaris_amd64.s.
// Accessed via assembly in x/sys/unix.
//go:linkname raw_sysvicall6 syscall.rawSysvicall6
extern function raw_sysvicall6(trap: uintptr, nargs: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, Errno)

// Accessed via assembly in x/sys/unix and x/net/lif.
//go:linkname sysvicall6 syscall.sysvicall6
extern function sysvicall6(trap: uintptr, nargs: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, Errno)

export struct SockaddrDatalink {
    export family: uint16,
    export index: uint16,
    export type: uint8,
    export nlen: uint8,
    export alen: uint8,
    export slen: uint8,
    export data: [int8; 244],
    raw: RawSockaddrDatalink,
}

//go:linkname dirent_ino syscall.direntIno
function dirent_ino(buf: [byte]) -> (uint64, boolean) {
    return read_int(buf, unsafe::offsetof(Dirent {}.ino), unsafe::sizeof(Dirent {}.ino))
}

//go:linkname dirent_reclen syscall.direntReclen
function dirent_reclen(buf: [byte]) -> (uint64, boolean) {
    return read_int(buf, unsafe::offsetof(Dirent {}.reclen), unsafe::sizeof(Dirent {}.reclen))
}

//go:linkname dirent_namlen syscall.direntNamlen
function dirent_namlen(buf: [byte]) -> (uint64, boolean) {
    let (reclen, ok) = dirent_reclen(buf)
    if not ok {
        return (0, false)
    }
    return (reclen - (unsafe::offsetof(Dirent {}.name) as uint64), true)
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

//go:linkname accept4 syscall.Accept4
export function accept4(fd: integer, flags: integer) -> (integer, Sockaddr, Error) {
    let mutable rsa = RawSockaddrAny {}
    let mutable addrlen: Socklen = SIZEOF_SOCKADDR_ANY
    let (nfd, mutable err) = accept4_inner(fd, &rsa, &addrlen, flags)
    if err != nil {
        return (0, nil, err)
    }
    if addrlen > SIZEOF_SOCKADDR_ANY {
        panic("RawSockaddrAny too small")
    }
    let mutable sa: Sockaddr = nil
    (sa, err) = any_to_sockaddr(&rsa)
    if err != nil {
        close(nfd)
        return (0, nil, err)
    }
    return (nfd, sa, nil)
}

function (mutable sa: &SockaddrInet4).sockaddr() -> (unsafe::Pointer, Socklen, Error) {
    if sa.port < 0 or sa.port > 0xFFFF {
        return (nil, 0, EINVAL)
    }
    sa.raw.family = AF_INET
    let mutable p = (&sa.raw.port) as unsafe::Pointer as &[byte; 2]
    p[0] = (sa.port >> 8) as byte
    p[1] = sa.port as byte
    sa.raw.addr = sa.addr
    return ((&sa.raw) as unsafe::Pointer, SIZEOF_SOCKADDR_INET4, nil)
}

function (mutable sa: &SockaddrInet6).sockaddr() -> (unsafe::Pointer, Socklen, Error) {
    if sa.port < 0 or sa.port > 0xFFFF {
        return (nil, 0, EINVAL)
    }
    sa.raw.family = AF_INET6
    let mutable p = (&sa.raw.port) as unsafe::Pointer as &[byte; 2]
    p[0] = (sa.port >> 8) as byte
    p[1] = sa.port as byte
    sa.raw.scope_id = sa.zone_id
    sa.raw.addr = sa.addr
    return ((&sa.raw) as unsafe::Pointer, SIZEOF_SOCKADDR_INET6, nil)
}

function (mutable sa: &SockaddrUnix).sockaddr() -> (unsafe::Pointer, Socklen, Error) {
    let name = sa.name
    let n = name.length()
    if n >= sa.raw.path.length() {
        return (nil, 0, EINVAL)
    }
    sa.raw.family = AF_UNIX
    {
        let mutable i = 0
        while i < n {
            sa.raw.path[i] = name[i] as int8
            i += 1
        }
    }
    let mutable sl = 2 as Socklen
    if n > 0 {
        sl += (n as Socklen) + 1
    }
    if sa.raw.path[0] == '@' or (sa.raw.path[0] == 0 and sl > 3) {
        sa.raw.path[0] = 0
        sl -= 1
    }
    return ((&sa.raw) as unsafe::Pointer, sl, nil)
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
    return any_to_sockaddr(&rsa)
}

export const IMPLEMENTS_GETWD = true

//go:linkname getwd syscall.Getwd
export function getwd() -> (string, Error) {
    let mutable err: Error = nil
    let buf: [byte; PATH_MAX] = ([byte; 1024])::zero()
    (_, err) = getcwd(buf[0..])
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
    return getdents(fd, buf, &uintptr::zero())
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

//go:linkname wait4_inner syscall.wait4
extern function wait4_inner(pid: uintptr, wstatus: &WaitStatus, options: uintptr, rusage: &Rusage) -> (uintptr, uintptr)

//go:linkname wait4 syscall.Wait4
export function wait4(pid: integer, wstatus: &WaitStatus, options: integer, rusage: &Rusage) -> (integer, Error) {
    let mutable err: Error = nil
    let (r0, e1) = wait4_inner(pid as uintptr, wstatus, options as uintptr, rusage)
    if e1 != 0 {
        err = e1 as Errno
    }
    return (r0 as integer, err)
}

//go:linkname gethostname_inner syscall.gethostname
extern function gethostname_inner() -> (string, uintptr)

//go:linkname gethostname syscall.Gethostname
export function gethostname() -> (string, Error) {
    let mutable name: string = ""
    let mutable err: Error = nil
    let mutable e1: uintptr = 0
    (name, e1) = gethostname_inner()
    if e1 != 0 {
        err = e1 as Errno
    }
    return (name, err)
}

//go:linkname utimes_nano syscall.UtimesNano
export function utimes_nano(path: string, mutable ts: [Timespec]) -> Error {
    if ts.length() != 2 {
        return EINVAL
    }
    return utimensat(AT_FDCWD, path, (&ts[0]) as unsafe::Pointer as &[Timespec; 2], 0)
}

//go:linkname fcntl_flock syscall.FcntlFlock
// fcntl_flock performs a fcntl syscall for the `F_GETLK`, `F_SETLK` or `F_SETLKW` command.
export function fcntl_flock(fd: uintptr, cmd: integer, lk: &Flock_t) -> Error {
    let (_, _, e1) = sysvicall6((&libc_fcntl) as unsafe::Pointer as uintptr, 3, fd as uintptr, cmd as uintptr, lk as unsafe::Pointer as uintptr, 0, 0, 0)
    if e1 != 0 {
        return e1
    }
    return nil
}

//go:linkname any_to_sockaddr syscall.anyToSockaddr
function any_to_sockaddr(rsa: &RawSockaddrAny) -> (Sockaddr, Error) {
    when rsa.addr.family is {
        AF_UNIX => {
            let mutable pp = rsa as unsafe::Pointer as &RawSockaddrUnix
            let mutable sa = &SockaddrUnix {}
            let mutable n = 0
            while n < pp.path.length() and pp.path[n] != 0 {
                n += 1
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
    (sa, err) = any_to_sockaddr(&rsa)
    if err != nil {
        close(nfd)
        nfd = 0
    }
    return (nfd, sa, err)
}

//go:linkname recvmsg_raw syscall.recvmsgRaw
function recvmsg_raw(fd: integer, mutable p: [byte], mutable oob: [byte], flags: integer, rsa: &RawSockaddrAny) -> (integer, integer, integer, Error) {
    let mutable n: integer = 0
    let mutable oobn: integer = 0
    let recvflags: integer = 0
    let mutable err: Error = nil
    let mutable msg = Msghdr {}
    msg.name = rsa as unsafe::Pointer as &byte
    msg.namelen = SIZEOF_SOCKADDR_ANY as uint32
    let mutable iov = Iovec {}
    if p.length() > 0 {
        iov.base = (&p[0]) as unsafe::Pointer as &int8
        iov.set_len(p.length())
    }
    let mutable dummy: int8 = 0
    if oob.length() > 0 {
        if p.length() == 0 {
            iov.base = &dummy
            iov.set_len(1)
        }
        msg.accrights = (&oob[0]) as unsafe::Pointer as &int8
        msg.accrightslen = oob.length() as int32
    }
    msg.iov = &iov
    msg.iovlen = 1
    {
        (n, err) = recvmsg_inner(fd, &msg, flags)
        if err != nil {
            return (n, oobn, recvflags, err)
        }
    }
    oobn = msg.accrightslen as integer
    return (n, oobn, recvflags, err)
}

//go:linkname sendmsg_n_inner syscall.sendmsgN
function sendmsg_n_inner(fd: integer, mutable p: [byte], mutable oob: [byte], ptr: unsafe::Pointer, salen: Socklen, flags: integer) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    let mutable msg = Msghdr {}
    msg.name = ptr as unsafe::Pointer as &byte
    msg.namelen = salen as uint32
    let mutable iov = Iovec {}
    if p.length() > 0 {
        iov.base = (&p[0]) as unsafe::Pointer as &int8
        iov.set_len(p.length())
    }
    let mutable dummy: int8 = 0
    if oob.length() > 0 {
        if p.length() == 0 {
            iov.base = &dummy
            iov.set_len(1)
        }
        msg.accrights = (&oob[0]) as unsafe::Pointer as &int8
        msg.accrightslen = oob.length() as int32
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

//go:linkname getexecname syscall.Getexecname
export function getexecname() -> (string, Error) {
    let mutable err: Error = nil
    let mutable ptr: unsafe::Pointer = nil
    (ptr, err) = getexecname_inner()
    if err != nil {
        return ("", err)
    }
    let bytes = (ptr as &[byte; 1 << 29])[..]
    for (i, b) in bytes {
        if b == 0 {
            return (bytes[..<i] as string, nil)
        }
    }
    panic("unreachable")
}

function readlen(fd: integer, buf: &byte, nbuf: integer) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    let (r0, _, e1) = sysvicall6((&libc_read) as unsafe::Pointer as uintptr, 3, fd as uintptr, buf as unsafe::Pointer as uintptr, nbuf as uintptr, 0, 0, 0)
    n = r0 as integer
    if e1 != 0 {
        err = e1
    }
    return (n, err)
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

//go:linkname utimes syscall.Utimes
export function utimes(path: string, mutable tv: [Timeval]) -> Error {
    if tv.length() != 2 {
        return EINVAL
    }
    return utimes_inner(path, (&tv[0]) as unsafe::Pointer as &[Timeval; 2])
}

//go:cgo_ldflag "-lxnet"
//go:cgo_ldflag "-lsocket"
