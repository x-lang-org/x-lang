// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build aix
// Aix system calls.
// This file is compiled as ordinary Go code,
// but it is also input to mksyscall,
// which parses the //sys lines and generates system call stubs.
// Note that sometimes we use a lowercase //sys name and
// wrap it in our own nicer implementation.

// X 0.0.1 — src/cmd/vendor/golang.org/x/sys/unix/syscall_aix.x
module unix

import unsafe

//x:linkname access cmd/vendor/golang.org/x/sys/unix.Access
export function access(path: string, mode: uint32) -> Error {
    return faccessat(AT_FDCWD, path, mode, 0)
}

//x:linkname chmod cmd/vendor/golang.org/x/sys/unix.Chmod
export function chmod(path: string, mode: uint32) -> Error {
    return fchmodat(AT_FDCWD, path, mode, 0)
}

//x:linkname chown cmd/vendor/golang.org/x/sys/unix.Chown
export function chown(path: string, uid: integer, gid: integer) -> Error {
    return fchownat(AT_FDCWD, path, uid, gid, 0)
}

//x:linkname creat cmd/vendor/golang.org/x/sys/unix.Creat
export function creat(path: string, mode: uint32) -> (integer, Error) {
    return open(path, O_CREAT | O_WRONLY | O_TRUNC, mode)
}

//x:linkname utimes cmd/vendor/golang.org/x/sys/unix.Utimes
export function utimes(path: string, mutable tv: [Timeval]) -> Error {
    if tv.length() != 2 {
        return EINVAL
    }
    return utimes_inner(path, (&tv[0]) as unsafe::Pointer as &[Timeval; 2])
}

//x:linkname utimes_nano cmd/vendor/golang.org/x/sys/unix.UtimesNano
export function utimes_nano(path: string, mutable ts: [Timespec]) -> Error {
    if ts.length() != 2 {
        return EINVAL
    }
    return utimensat(AT_FDCWD, path, (&ts[0]) as unsafe::Pointer as &[Timespec; 2], 0)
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
    if n > sa.raw.path.length() {
        return (nil, 0, EINVAL)
    }
    if n == sa.raw.path.length() and name[0] != '@' {
        return (nil, 0, EINVAL)
    }
    sa.raw.family = AF_UNIX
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
    if sa.raw.path[0] == '@' or (sa.raw.path[0] == 0 and sl > 3) {
        sa.raw.path[0] = 0
        sl -= 1
    }
    return ((&sa.raw) as unsafe::Pointer, sl, nil)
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
    return any_to_sockaddr(fd, &rsa)
}

export const IMPLEMENTS_GETWD = true

//x:linkname getwd cmd/vendor/golang.org/x/sys/unix.Getwd
export function getwd() -> (string, Error) {
    {
        let mutable len = 4096 as uint64
        loop {
            let b = ([byte])::with_length(len)
            let err = getcwd_inner(b)
            if err == nil {
                let mutable i = 0
                while b[i] != 0 {
                    i += 1
                }
                return (b[0..<i] as string, nil)
            }
            if err != ERANGE {
                return ("", err)
            }
            len *= 2
        }
    }
}

//x:linkname getcwd cmd/vendor/golang.org/x/sys/unix.Getcwd
export function getcwd(buf: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    err = getcwd_inner(buf)
    if err == nil {
        let mutable i = 0
        while buf[i] != 0 {
            i += 1
        }
        n = i + 1
    }
    return (n, err)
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

//x:linkname accept cmd/vendor/golang.org/x/sys/unix.Accept
export function accept(fd: integer) -> (integer, Sockaddr, Error) {
    let mutable nfd: integer = 0
    let mutable sa: Sockaddr = nil
    let mutable err: Error = nil
    let mutable rsa = RawSockaddrAny {}
    let mutable len: Socklen = SIZEOF_SOCKADDR_ANY
    (nfd, err) = accept_inner(fd, &rsa, &len)
    if nfd == -1 {
        return (nfd, sa, err)
    }
    (sa, err) = any_to_sockaddr(fd, &rsa)
    if err != nil {
        close(nfd)
        nfd = 0
    }
    return (nfd, sa, err)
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
        if n == -1 {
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

//x:linkname any_to_sockaddr cmd/vendor/golang.org/x/sys/unix.anyToSockaddr
function any_to_sockaddr(fd: integer, rsa: &RawSockaddrAny) -> (Sockaddr, Error) {
    when rsa.addr.family is {
        AF_UNIX => {
            let mutable pp = rsa as unsafe::Pointer as &RawSockaddrUnix
            let mutable sa = &SockaddrUnix {}
            let mutable n = SIZEOF_SOCKADDR_UNIX - 3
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

//x:linkname gettimeofday cmd/vendor/golang.org/x/sys/unix.Gettimeofday
export function gettimeofday(tv: &Timeval) -> Error {
    let mutable err: Error = nil
    err = gettimeofday_inner(tv, nil)
    return err
}

//x:linkname sendfile cmd/vendor/golang.org/x/sys/unix.Sendfile
export function sendfile(outfd: integer, infd: integer, offset: &int64, count: integer) -> (integer, Error) {
    if RACEENABLED {
        race_release_merge((&io_sync) as unsafe::Pointer)
    }
    return sendfile_inner(outfd, infd, offset, count)
}

//x:linkname sendfile_inner cmd/vendor/golang.org/x/sys/unix.sendfile
// TODO
function sendfile_inner(outfd: integer, infd: integer, offset: &int64, count: integer) -> (integer, Error) {
    return (-1, ENOSYS)
}

//x:linkname dirent_ino cmd/vendor/golang.org/x/sys/unix.direntIno
function dirent_ino(buf: [byte]) -> (uint64, boolean) {
    return read_int(buf, unsafe::offsetof(Dirent {}.ino), unsafe::sizeof(Dirent {}.ino))
}

//x:linkname dirent_reclen cmd/vendor/golang.org/x/sys/unix.direntReclen
function dirent_reclen(buf: [byte]) -> (uint64, boolean) {
    return read_int(buf, unsafe::offsetof(Dirent {}.reclen), unsafe::sizeof(Dirent {}.reclen))
}

//x:linkname dirent_namlen cmd/vendor/golang.org/x/sys/unix.direntNamlen
function dirent_namlen(buf: [byte]) -> (uint64, boolean) {
    let (reclen, ok) = dirent_reclen(buf)
    if not ok {
        return (0, false)
    }
    return (reclen - (unsafe::offsetof(Dirent {}.name) as uint64), true)
}

//x:linkname getdents cmd/vendor/golang.org/x/sys/unix.Getdents
export function getdents(fd: integer, buf: [byte]) -> (integer, Error) {
    return getdirent(fd, buf)
}

//x:linkname wait4 cmd/vendor/golang.org/x/sys/unix.Wait4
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

//x:linkname fsync cmd/vendor/golang.org/x/sys/unix.Fsync
export function fsync(fd: integer) -> Error {
    return fsync_range(fd, O_SYNC, 0, 0)
}

//x:linkname pipe cmd/vendor/golang.org/x/sys/unix.Pipe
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

//x:linkname poll cmd/vendor/golang.org/x/sys/unix.Poll
export function poll(mutable fds: [PollFd], timeout: integer) -> (integer, Error) {
    if fds.length() == 0 {
        return poll_inner(nil, 0, timeout)
    }
    return poll_inner(&fds[0], fds.length(), timeout)
}

//x:linkname unmount cmd/vendor/golang.org/x/sys/unix.Unmount
export function unmount(target: string, flags: integer) -> Error {
    if flags != 0 {
        return ENOSYS
    }
    return umount(target)
}
