// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Aix system calls.
// This file is compiled as ordinary Go code,
// but it is also input to mksyscall,
// which parses the //sys lines and generates system call stubs.
// Note that sometimes we use a lowercase //sys name and
// wrap it in our own nicer implementation.

// Translated from go1.27.5 src/syscall/syscall_aix.go
module syscall

import unsafe

//go:linkname syscall syscall.Syscall
export extern function syscall(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr, Errno)

//go:linkname syscall6 syscall.Syscall6
export extern function syscall6(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, Errno)

//go:linkname raw_syscall syscall.RawSyscall
export extern function raw_syscall(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr, Errno)

//go:linkname raw_syscall6 syscall.RawSyscall6
export extern function raw_syscall6(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, Errno)

// Implemented in runtime/syscall_aix.go.
// Accessed in assembly in x/sys/unix and x/sys/cpu.
//go:linkname raw_syscall6_inner syscall.rawSyscall6
extern function raw_syscall6_inner(trap: uintptr, nargs: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, Errno)

//go:linkname syscall6_inner syscall.syscall6
extern function syscall6_inner(trap: uintptr, nargs: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, Errno)

export const TIOCSCTTY = 1

export const SYS_EXECVE = 2

export const SYS_FCNTL = 3

export const F_DUPFD_CLOEXEC = 0

// AF_LOCAL doesn't exist on AIX
export const AF_LOCAL = AF_UNIX

const F_DUP2_FD_CLOEXEC = 0

export function (ts: &StTimespec_t).unix() -> (int64, int64) {
    return (ts.sec as int64, ts.nsec as int64)
}

export function (ts: &StTimespec_t).nano() -> int64 {
    return (ts.sec as int64) * 1e9 + (ts.nsec as int64)
}

//go:linkname access syscall.Access
export function access(path: string, mode: uint32) -> Error {
    return faccessat(AT_FDCWD, path, mode, 0)
}

//go:linkname pipe syscall.Pipe
export function pipe(mutable p: [integer]) -> Error {
    let mutable err: Error = nil
    if p.length() != 2 {
        return EINVAL
    }
    let mutable pp: [C_int; 2] = ([C_int; 2])::zero()
    err = pipe_inner(&pp)
    if err == nil {
        p[0] = pp[0] as integer
        p[1] = pp[1] as integer
    }
    return err
}

//go:linkname readlink syscall.Readlink
export function readlink(path: string, buf: [byte]) -> (integer, Error) {
    let s = buf.length() as uint64
    return readlink_inner(path, buf, s)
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
    return utimensat(AT_FDCWD, path, (&ts[0]) as unsafe::Pointer as &[Timespec; 2], 0)
}

//go:linkname unlinkat syscall.Unlinkat
export function unlinkat(dirfd: integer, path: string) -> Error {
    return unlinkat_inner(dirfd, path, 0)
}

export const IMPLEMENTS_GETWD = true

//go:linkname getwd syscall.Getwd
export function getwd() -> (string, Error) {
    {
        let mutable len = 4096 as uint64
        loop {
            let mutable b = ([byte])::with_length(len)
            let err = getcwd_inner(&b[0], len)
            if err == nil {
                let n = clen(b[..])
                if n < 1 {
                    return ("", EINVAL)
                }
                return (b[..<n] as string, nil)
            }
            if err != ERANGE {
                return ("", err)
            }
            len *= 2
        }
    }
}

//go:linkname getcwd syscall.Getcwd
export function getcwd(mutable buf: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    err = getcwd_inner(&buf[0], buf.length() as uint64)
    if err == nil {
        let mutable i = 0
        while buf[i] != 0 {
            i += 1
        }
        n = i + 1
    }
    return (n, err)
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

//go:linkname gettimeofday syscall.Gettimeofday
export function gettimeofday(tv: &Timeval) -> Error {
    let mutable err: Error = nil
    err = gettimeofday_inner(tv, nil)
    return err
}

//go:linkname sendfile_inner syscall.sendfile
// TODO
function sendfile_inner(outfd: integer, infd: integer, offset: &int64, count: integer) -> (integer, Error) {
    return (-1, ENOSYS)
}

//go:linkname read_dirent syscall.ReadDirent
export function read_dirent(fd: integer, buf: [byte]) -> (integer, Error) {
    return getdirent(fd, buf)
}

//go:linkname wait4 syscall.Wait4
export function wait4(pid: integer, mutable wstatus: &WaitStatus, options: integer, rusage: &Rusage) -> (integer, Error) {
    let mutable wpid: integer = 0
    let mutable err: Error = nil
    let mutable status: C_int = 0
    let mutable r: Pid_t = 0
    err = ERESTART
    while err == ERESTART {
        (r, err) = wait4_inner(pid as Pid_t, &status, options, rusage)
    }
    wpid = r as integer
    if wstatus != nil {
        *wstatus = status as WaitStatus
    }
    return (wpid, err)
}

//go:linkname fsync syscall.Fsync
export function fsync(fd: integer) -> Error {
    return fsync_range(fd, O_SYNC, 0, 0)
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

function (mutable sa: &RawSockaddrUnix).set_len(n: integer) {
    sa.len = (3 + n) as uint8
}

function (mutable sa: &SockaddrUnix).sockaddr() -> (unsafe::Pointer, Socklen, Error) {
    let name = sa.name
    let n = name.length()
    if n > sa.raw.path.length() {
        return (nil, 0, EINVAL)
    }
    sa.raw.family = AF_UNIX
    sa.raw.set_len(n)
    {
        let mutable i = 0
        while i < n {
            sa.raw.path[i] = name[i] as uint8
            i += 1
        }
    }
    let mutable sl = 2 as Socklen
    if n > 0 {
        sl += (n as Socklen) + 1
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
        let mutable sock_type: integer = 0
        (sock_type, err) = getsockopt_int(fd, SOL_SOCKET, SO_TYPE)
        if err != nil {
            return (n, oobn, recvflags, err)
        }
        if sock_type != SOCK_DGRAM and p.length() == 0 {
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
        let mutable sock_type: integer = 0
        (sock_type, err) = getsockopt_int(fd, SOL_SOCKET, SO_TYPE)
        if err != nil {
            return (0, err)
        }
        if sock_type != SOCK_DGRAM and p.length() == 0 {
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

function (sa: &RawSockaddrUnix).get_len() -> (integer, Error) {
    let mutable n = SIZEOF_SOCKADDR_UNIX - 3
    {
        let mutable i = 0
        while i < n {
            if sa.path[i] == 0 {
                n = i
                break
            }
            i += 1
        }
    }
    return (n, nil)
}

//go:linkname any_to_sockaddr syscall.anyToSockaddr
function any_to_sockaddr(rsa: &RawSockaddrAny) -> (Sockaddr, Error) {
    when rsa.addr.family is {
        AF_UNIX => {
            let mutable pp = rsa as unsafe::Pointer as &RawSockaddrUnix
            let mutable sa = &SockaddrUnix {}
            let (n, err) = pp.get_len()
            if err != nil {
                return (nil, err)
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
            sa.addr = pp.addr
            return (sa, nil)
        }
    }
    return (nil, EAFNOSUPPORT)
}

export struct SockaddrDatalink {
    export len: uint8,
    export family: uint8,
    export index: uint16,
    export type: uint8,
    export nlen: uint8,
    export alen: uint8,
    export slen: uint8,
    export data: [uint8; 120],
    raw: RawSockaddrDatalink,
}

export type WaitStatus = uint32

export function (w: WaitStatus).stopped() -> boolean {
    return w & 0x40 != 0
}

export function (w: WaitStatus).stop_signal() -> Signal {
    if not w.stopped() {
        return -1
    }
    return ((w >> 8) as Signal) & 0xFF
}

export function (w: WaitStatus).exited() -> boolean {
    return w & 0xFF == 0
}

export function (w: WaitStatus).exit_status() -> integer {
    if not w.exited() {
        return -1
    }
    return ((w >> 8) & 0xFF) as integer
}

export function (w: WaitStatus).signaled() -> boolean {
    return w & 0x40 == 0 and w & 0xFF != 0
}

export function (w: WaitStatus).signal() -> Signal {
    if not w.signaled() {
        return -1
    }
    return ((w >> 16) as Signal) & 0xFF
}

export function (w: WaitStatus).continued() -> boolean {
    return w & 0x01000000 != 0
}

export function (w: WaitStatus).core_dump() -> boolean {
    return w & 0x80 == 0x80
}

export function (w: WaitStatus).trap_cause() -> integer {
    return -1
}

function raw_ptrace(request: integer, pid: integer, addr: &byte, data: &byte) -> Errno {
    if request == PTRACE_TRACEME {
        let err = ptrace64(PT_TRACE_ME, 0, 0, 0, 0)
        if err != nil {
            return assert_as<Errno>(err)
        }
        return 0
    }
    return ENOSYS
}

//go:linkname ptrace_peek syscall.ptracePeek
function ptrace_peek(pid: integer, mutable addr: uintptr, mutable out: [byte]) -> (integer, Error) {
    let mutable err: Error = nil
    let mutable n = 0
    while out.length() > 0 {
        let mutable bsize = out.length()
        if bsize > 1024 {
            bsize = 1024
        }
        err = ptrace64_ptr(PT_READ_BLOCK, pid as int64, addr as int64, bsize, (&out[0]) as unsafe::Pointer)
        if err != nil {
            return (0, err)
        }
        addr += bsize as uintptr
        n += bsize
        out = out[n..]
    }
    return (n, nil)
}

//go:linkname ptrace_peek_text syscall.PtracePeekText
export function ptrace_peek_text(pid: integer, addr: uintptr, out: [byte]) -> (integer, Error) {
    return ptrace_peek(pid, addr, out)
}

//go:linkname ptrace_peek_data syscall.PtracePeekData
export function ptrace_peek_data(pid: integer, addr: uintptr, out: [byte]) -> (integer, Error) {
    return ptrace_peek(pid, addr, out)
}

//go:linkname ptrace_poke syscall.ptracePoke
function ptrace_poke(pid: integer, mutable addr: uintptr, mutable data: [byte]) -> (integer, Error) {
    let mutable err: Error = nil
    let mutable n = 0
    while data.length() > 0 {
        let mutable bsize = data.length()
        if bsize > 1024 {
            bsize = 1024
        }
        err = ptrace64_ptr(PT_WRITE_BLOCK, pid as int64, addr as int64, bsize, (&data[0]) as unsafe::Pointer)
        if err != nil {
            return (0, err)
        }
        addr += bsize as uintptr
        n += bsize
        data = data[n..]
    }
    return (n, nil)
}

//go:linkname ptrace_poke_text syscall.PtracePokeText
export function ptrace_poke_text(pid: integer, addr: uintptr, data: [byte]) -> (integer, Error) {
    return ptrace_poke(pid, addr, data)
}

//go:linkname ptrace_poke_data syscall.PtracePokeData
export function ptrace_poke_data(pid: integer, addr: uintptr, data: [byte]) -> (integer, Error) {
    return ptrace_poke(pid, addr, data)
}

//go:linkname ptrace_cont syscall.PtraceCont
export function ptrace_cont(pid: integer, signal: integer) -> Error {
    return ptrace64(PT_CONTINUE, pid as int64, 1, signal, 0)
}

//go:linkname ptrace_single_step syscall.PtraceSingleStep
export function ptrace_single_step(pid: integer) -> Error {
    return ptrace64(PT_STEP, pid as int64, 1, 0, 0)
}

//go:linkname ptrace_attach syscall.PtraceAttach
export function ptrace_attach(pid: integer) -> Error {
    return ptrace64(PT_ATTACH, pid as int64, 0, 0, 0)
}

//go:linkname ptrace_detach syscall.PtraceDetach
export function ptrace_detach(pid: integer) -> Error {
    return ptrace64(PT_DETACH, pid as int64, 0, 0, 0)
}

//go:linkname set_timespec syscall.setTimespec
function set_timespec(sec: int64, nsec: int64) -> Timespec {
    return Timespec { sec: sec, nsec: nsec }
}

//go:linkname set_timeval syscall.setTimeval
function set_timeval(sec: int64, usec: int64) -> Timeval {
    return Timeval { sec: sec, usec: usec as int32 }
}

function readlen(fd: integer, buf: &byte, nbuf: integer) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    let (r0, _, e1) = syscall6_inner((&libc_read) as unsafe::Pointer as uintptr, 3, fd as uintptr, buf as unsafe::Pointer as uintptr, nbuf as uintptr, 0, 0, 0)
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
