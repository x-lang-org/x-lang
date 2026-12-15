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

// X 0.0.1 — src/cmd/vendor/golang.org/x/sys/unix/syscall_solaris.x
module unix

import fmt
import os
import runtime
import sync as sync_pkg
import syscall as syscall_pkg
import unsafe

// Implemented in runtime/syscall_solaris.go.
type SyscallFunc = uintptr

//x:linkname raw_sysvicall6 cmd/vendor/golang.org/x/sys/unix.rawSysvicall6
extern function raw_sysvicall6(trap: uintptr, nargs: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, syscall_pkg::Errno)

extern function sysvicall6(trap: uintptr, nargs: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, syscall_pkg::Errno)

// SockaddrDatalink implements the Sockaddr interface for AF_LINK type sockets.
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

//x:linkname pipe cmd/vendor/golang.org/x/sys/unix.Pipe
export function pipe(mutable p: [integer]) -> Error {
    let mutable err: Error = nil
    if p.length() != 2 {
        return EINVAL
    }
    let mutable pp: [C_int; 2] = ([C_int; 2])::zero()
    let (n, _re_0_1) = pipe_inner(&pp)
    err = _re_0_1
    if n != 0 {
        return err
    }
    if err == nil {
        p[0] = pp[0] as integer
        p[1] = pp[1] as integer
    }
    return nil
}

//x:linkname pipe2 cmd/vendor/golang.org/x/sys/unix.Pipe2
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

export const IMPLEMENTS_GETWD = true

//x:linkname getwd cmd/vendor/golang.org/x/sys/unix.Getwd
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

//x:linkname getgroups cmd/vendor/golang.org/x/sys/unix.Getgroups
export function getgroups() -> ([integer], Error) {
    let mutable gids: [integer] = nil
    let mutable err: Error = nil
    let (mutable n, _re_1_1) = getgroups_inner(0, nil)
    err = _re_1_1
    if n < 0 or n > 1024 {
        if err != nil {
            return (nil, err)
        }
        return (nil, EINVAL)
    } else if n == 0 {
        return (nil, nil)
    }
    let mutable a = ([Gid_t])::with_length(n)
    (n, err) = getgroups_inner(n, &a[0])
    if n == -1 {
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

//x:linkname read_dirent cmd/vendor/golang.org/x/sys/unix.ReadDirent
// read_dirent reads directory entries from fd and writes them into buf.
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
    let mutable status: C_int = 0
    let (rpid, err) = wait4_inner(pid as int32, &status, options, rusage)
    let wpid = rpid as integer
    if wpid == -1 {
        return (wpid, err)
    }
    if wstatus != nil {
        *wstatus = status as WaitStatus
    }
    return (wpid, nil)
}

//x:linkname gethostname cmd/vendor/golang.org/x/sys/unix.Gethostname
export function gethostname() -> (string, Error) {
    let mutable err: Error = nil
    let buf: [byte; MAX_HOST_NAME_LEN] = ([byte; 256])::zero()
    let (mutable n, _re_2_1) = gethostname_inner(buf[..])
    err = _re_2_1
    if n != 0 {
        return ("", err)
    }
    n = clen(buf[..])
    if n < 1 {
        return ("", EFAULT)
    }
    return (buf[..<n] as string, nil)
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
        return utimensat(AT_FDCWD, path, nil, 0)
    }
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

//x:linkname fcntl_int cmd/vendor/golang.org/x/sys/unix.FcntlInt
// fcntl_int performs a fcntl syscall on fd with the provided command and argument.
export function fcntl_int(fd: uintptr, cmd: integer, arg: integer) -> (integer, Error) {
    let (valptr, _, errno) = sysvicall6((&procfcntl) as unsafe::Pointer as uintptr, 3, fd as uintptr, cmd as uintptr, arg as uintptr, 0, 0, 0)
    let mutable err: Error = nil
    if errno != 0 {
        err = errno
    }
    return (valptr as integer, err)
}

//x:linkname fcntl_flock cmd/vendor/golang.org/x/sys/unix.FcntlFlock
// fcntl_flock performs a fcntl syscall for the F_GETLK, F_SETLK or F_SETLKW command.
export function fcntl_flock(fd: uintptr, cmd: integer, lk: &Flock_t) -> Error {
    let (_, _, e1) = sysvicall6((&procfcntl) as unsafe::Pointer as uintptr, 3, fd as uintptr, cmd as uintptr, lk as unsafe::Pointer as uintptr, 0, 0, 0)
    if e1 != 0 {
        return e1
    }
    return nil
}

//x:linkname futimesat cmd/vendor/golang.org/x/sys/unix.Futimesat
export function futimesat(dirfd: integer, path: string, mutable tv: [Timeval]) -> Error {
    let (pathp, err) = byte_ptr_from_string(path)
    if err != nil {
        return err
    }
    if tv == nil {
        return futimesat_inner(dirfd, pathp, nil)
    }
    if tv.length() != 2 {
        return EINVAL
    }
    return futimesat_inner(dirfd, pathp, (&tv[0]) as unsafe::Pointer as &[Timeval; 2])
}

//x:linkname futimes cmd/vendor/golang.org/x/sys/unix.Futimes
// Solaris doesn't have an futimes function because it allows NULL to be
// specified as the path for futimesat. However, Go doesn't like
// NULL-style string interfaces, so this simple wrapper is provided.
export function futimes(fd: integer, mutable tv: [Timeval]) -> Error {
    if tv == nil {
        return futimesat_inner(fd, nil, nil)
    }
    if tv.length() != 2 {
        return EINVAL
    }
    return futimesat_inner(fd, nil, (&tv[0]) as unsafe::Pointer as &[Timeval; 2])
}

//x:linkname any_to_sockaddr cmd/vendor/golang.org/x/sys/unix.anyToSockaddr
function any_to_sockaddr(fd: integer, rsa: &RawSockaddrAny) -> (Sockaddr, Error) {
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
function recvmsg_raw(fd: integer, mutable iov: [Iovec], oob: [byte], flags: integer, rsa: &RawSockaddrAny) -> (integer, integer, integer, Error) {
    let mutable n: integer = 0
    let mutable oobn: integer = 0
    let recvflags: integer = 0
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
        msg.accrightslen = oob.length() as int32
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
    oobn = msg.accrightslen as integer
    return (n, oobn, recvflags, err)
}

//x:linkname sendmsg_n_inner cmd/vendor/golang.org/x/sys/unix.sendmsgN
function sendmsg_n_inner(fd: integer, mutable iov: [Iovec], oob: [byte], ptr: unsafe::Pointer, salen: Socklen, flags: integer) -> (integer, Error) {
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
        msg.accrightslen = oob.length() as int32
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

//x:linkname acct cmd/vendor/golang.org/x/sys/unix.Acct
export function acct(path: string) -> Error {
    let mutable err: Error = nil
    if path.length() == 0 {
        return acct_inner(nil)
    }
    let (pathp, _re_3_1) = byte_ptr_from_string(path)
    err = _re_3_1
    if err != nil {
        return err
    }
    return acct_inner(pathp)
}

//x:linkname mkdev cmd/vendor/golang.org/x/sys/unix.Mkdev
export function mkdev(major: uint32, minor: uint32) -> uint64 {
    return makedev(NEWDEV, major as uint, minor as uint)
}

//x:linkname major cmd/vendor/golang.org/x/sys/unix.Major
export function major(dev: uint64) -> uint32 {
    return major_inner(NEWDEV, dev) as uint32
}

//x:linkname minor cmd/vendor/golang.org/x/sys/unix.Minor
export function minor(dev: uint64) -> uint32 {
    return minor_inner(NEWDEV, dev) as uint32
}

function ioctl(fd: integer, req: integer, arg: uintptr) -> Error {
    let mutable err: Error = nil
    (_, err) = ioctl_ret(fd, req, arg)
    return err
}

//x:linkname ioctl_ptr cmd/vendor/golang.org/x/sys/unix.ioctlPtr
function ioctl_ptr(fd: integer, req: integer, arg: unsafe::Pointer) -> Error {
    let mutable err: Error = nil
    (_, err) = ioctl_ptr_ret(fd, req, arg)
    return err
}

//x:linkname ioctl_set_termio cmd/vendor/golang.org/x/sys/unix.IoctlSetTermio
export function ioctl_set_termio(fd: integer, req: integer, value: &Termio) -> Error {
    return ioctl_ptr(fd, req, value as unsafe::Pointer)
}

//x:linkname ioctl_get_termio cmd/vendor/golang.org/x/sys/unix.IoctlGetTermio
export function ioctl_get_termio(fd: integer, req: integer) -> (&Termio, Error) {
    let mutable value = Termio {}
    let err = ioctl_ptr(fd, req, (&value) as unsafe::Pointer)
    return (&value, err)
}

//x:linkname poll cmd/vendor/golang.org/x/sys/unix.Poll
export function poll(mutable fds: [PollFd], timeout: integer) -> (integer, Error) {
    if fds.length() == 0 {
        return poll_inner(nil, 0, timeout)
    }
    return poll_inner(&fds[0], fds.length(), timeout)
}

//x:linkname sendfile cmd/vendor/golang.org/x/sys/unix.Sendfile
export function sendfile(outfd: integer, infd: integer, offset: &int64, count: integer) -> (integer, Error) {
    if RACEENABLED {
        race_release_merge((&io_sync) as unsafe::Pointer)
    }
    return sendfile_inner(outfd, infd, offset, count)
}

struct FileObjCookie {
    fobj: &FileObj,
    cookie: any,
}

// EventPort provides a safe abstraction on top of Solaris/illumos Event Ports.
export struct EventPort {
    port: integer,
    mu: sync_pkg::Mutex,
    fds: {uintptr: &FileObjCookie},
    paths: {string: &FileObjCookie},
    cookies: {&FileObjCookie: struct {}},
}

// PortEvent is an abstraction of the port_event C struct.
// Compare Source against PORT_SOURCE_FILE or PORT_SOURCE_FD
// to see if Path or Fd was the event source. The other will be
// uninitialized.
export struct PortEvent {
    export cookie: any,
    export events: int32,
    export fd: uintptr,
    export path: string,
    export source: uint16,
    fobj: &FileObj,
}

//x:linkname new_event_port cmd/vendor/golang.org/x/sys/unix.NewEventPort
// new_event_port creates a new EventPort including the
// underlying call to port_create(3c).
export function new_event_port() -> (&EventPort, Error) {
    let (port, err) = port_create()
    if err != nil {
        return (nil, err)
    }
    let e = &EventPort {
        port: port,
        fds: ({uintptr: &FileObjCookie})::new(),
        paths: ({string: &FileObjCookie})::new(),
        cookies: ({&FileObjCookie: struct {}})::new(),
    }
    return (e, nil)
}

// EventPort.close closes the event port.
export function (mutable e: &EventPort).close() -> Error {
    e.mu.lock()
    defer e.mu.unlock()
    let err = close(e.port)
    if err != nil {
        return err
    }
    e.fds = nil
    e.paths = nil
    e.cookies = nil
    return nil
}

// EventPort.path_is_watched checks to see if path is associated with this EventPort.
export function (mutable e: &EventPort).path_is_watched(path: string) -> boolean {
    e.mu.lock()
    defer e.mu.unlock()
    let (_, found) = e.paths[path]
    return found
}

// EventPort.fd_is_watched checks to see if fd is associated with this EventPort.
export function (mutable e: &EventPort).fd_is_watched(fd: uintptr) -> boolean {
    e.mu.lock()
    defer e.mu.unlock()
    let (_, found) = e.fds[fd]
    return found
}

// EventPort.associate_path wraps port_associate(3c) for a filesystem path including
// creating the necessary file_obj from the provided stat information.
export function (mutable e: &EventPort).associate_path(path: string, stat: os::FileInfo, events: integer, cookie: any) -> Error {
    e.mu.lock()
    defer e.mu.unlock()
    {
        let (_, found) = e.paths[path]
        if found {
            return fmt::errorf("%v is already associated with this Event Port", path)
        }
    }
    let (f_cookie, mutable err) = create_file_obj_cookie(path, stat, cookie)
    if err != nil {
        return err
    }
    (_, err) = port_associate(e.port, PORT_SOURCE_FILE, f_cookie.fobj as unsafe::Pointer as uintptr, events, f_cookie as unsafe::Pointer as &byte)
    if err != nil {
        return err
    }
    e.paths[path] = f_cookie
    e.cookies[f_cookie] = struct {}
    return nil
}

// EventPort.dissociate_path wraps port_dissociate(3c) for a filesystem path.
export function (mutable e: &EventPort).dissociate_path(path: string) -> Error {
    e.mu.lock()
    defer e.mu.unlock()
    let (f, ok) = e.paths[path]
    if not ok {
        return fmt::errorf("%v is not associated with this Event Port", path)
    }
    let (_, err) = port_dissociate(e.port, PORT_SOURCE_FILE, f.fobj as unsafe::Pointer as uintptr)
    if err != nil and err != ENOENT {
        return err
    }
    if err == nil {
        let f_cookie = e.paths[path]
        e.cookies.remove(f_cookie)
    }
    e.paths.remove(path)
    return err
}

// EventPort.associate_fd wraps calls to port_associate(3c) on file descriptors.
export function (mutable e: &EventPort).associate_fd(fd: uintptr, events: integer, cookie: any) -> Error {
    e.mu.lock()
    defer e.mu.unlock()
    {
        let (_, found) = e.fds[fd]
        if found {
            return fmt::errorf("%v is already associated with this Event Port", fd)
        }
    }
    let (f_cookie, mutable err) = create_file_obj_cookie("", nil, cookie)
    if err != nil {
        return err
    }
    (_, err) = port_associate(e.port, PORT_SOURCE_FD, fd, events, f_cookie as unsafe::Pointer as &byte)
    if err != nil {
        return err
    }
    e.fds[fd] = f_cookie
    e.cookies[f_cookie] = struct {}
    return nil
}

// EventPort.dissociate_fd wraps calls to port_dissociate(3c) on file descriptors.
export function (mutable e: &EventPort).dissociate_fd(fd: uintptr) -> Error {
    e.mu.lock()
    defer e.mu.unlock()
    let (_, ok) = e.fds[fd]
    if not ok {
        return fmt::errorf("%v is not associated with this Event Port", fd)
    }
    let (_, err) = port_dissociate(e.port, PORT_SOURCE_FD, fd)
    if err != nil and err != ENOENT {
        return err
    }
    if err == nil {
        let f_cookie = e.fds[fd]
        e.cookies.remove(f_cookie)
    }
    e.fds.remove(fd)
    return err
}

//x:linkname create_file_obj_cookie cmd/vendor/golang.org/x/sys/unix.createFileObjCookie
function create_file_obj_cookie(name: string, stat: os::FileInfo, cookie: any) -> (&FileObjCookie, Error) {
    let mutable f_cookie = &FileObjCookie {}
    f_cookie.cookie = cookie
    if name != "" and stat != nil {
        f_cookie.fobj = &FileObj {}
        let (mutable bs, err) = byte_slice_from_string(name)
        if err != nil {
            return (nil, err)
        }
        f_cookie.fobj.name = (&bs[0]) as unsafe::Pointer as &int8
        let s = assert_as<&syscall_pkg::Stat_t>(stat.sys())
        f_cookie.fobj.atim.sec = s.atim.sec
        f_cookie.fobj.atim.nsec = s.atim.nsec
        f_cookie.fobj.mtim.sec = s.mtim.sec
        f_cookie.fobj.mtim.nsec = s.mtim.nsec
        f_cookie.fobj.ctim.sec = s.ctim.sec
        f_cookie.fobj.ctim.nsec = s.ctim.nsec
    }
    return (f_cookie, nil)
}

// EventPort.get_one wraps port_get(3c) and returns a single PortEvent.
export function (mutable e: &EventPort).get_one(t: &Timespec) -> (&PortEvent, Error) {
    let pe = &PortEvent_inner {}
    let (_, mutable err) = port_get(e.port, pe, t)
    if err != nil {
        return (nil, err)
    }
    let p = &PortEvent {}
    e.mu.lock()
    defer e.mu.unlock()
    err = e.pe_int_to_ext(pe, p)
    if err != nil {
        return (nil, err)
    }
    return (p, nil)
}

// EventPort.pe_int_to_ext converts a cgo portEvent struct into the friendlier PortEvent
// NOTE: Always call this function while holding the e.mu mutex
function (e: &EventPort).pe_int_to_ext(pe_int: &PortEvent_inner, mutable pe_ext: &PortEvent) -> Error {
    if e.cookies == nil {
        return fmt::errorf("this EventPort is already closed")
    }
    pe_ext.events = pe_int.events
    pe_ext.source = pe_int.source
    let f_cookie = pe_int.user as unsafe::Pointer as &FileObjCookie
    let (_, found) = e.cookies[f_cookie]
    if not found {
        panic("unexpected event port address; may be due to kernel bug; see https://go.dev/issue/54254")
    }
    pe_ext.cookie = f_cookie.cookie
    e.cookies.remove(f_cookie)
    when pe_int.source is {
        PORT_SOURCE_FD => {
            pe_ext.fd = pe_int.object as uintptr
            {
                let (fobj, ok) = e.fds[pe_ext.fd]
                if ok {
                    if fobj == f_cookie {
                        e.fds.remove(pe_ext.fd)
                    }
                }
            }
        }
        PORT_SOURCE_FILE => {
            pe_ext.fobj = f_cookie.fobj
            pe_ext.path = byte_ptr_to_string(pe_ext.fobj.name as unsafe::Pointer as &byte)
            {
                let (fobj, ok) = e.paths[pe_ext.path]
                if ok {
                    if fobj == f_cookie {
                        e.paths.remove(pe_ext.path)
                    }
                }
            }
        }
    }
    return nil
}

// EventPort.pending wraps port_getn(3c) and returns how many events are pending.
export function (e: &EventPort).pending() -> (integer, Error) {
    let mutable n: uint32 = 0
    let (_, err) = port_getn(e.port, nil, 0, &n, nil)
    return (n as integer, err)
}

// EventPort.get wraps port_getn(3c) and fills a slice of PortEvent.
// It will block until either min events have been received
// or the timeout has been exceeded. It will return how many
// events were actually received along with any error information.
export function (mutable e: &EventPort).get(mutable s: [PortEvent], min: integer, timeout: &Timespec) -> (integer, Error) {
    if min == 0 {
        return (0, fmt::errorf("need to request at least one event or use Pending() instead"))
    }
    if s.length() < min {
        return (0, fmt::errorf("len(s) (%d) is less than min events requested (%d)", s.length(), min))
    }
    let mutable got = min as uint32
    let max = s.length() as uint32
    let mutable err: Error = nil
    let mutable ps = ([PortEvent_inner])::with_length(max)
    (_, err) = port_getn(e.port, &ps[0], max, &got, timeout)
    if err != nil and err != ETIME {
        return (0, err)
    }
    e.mu.lock()
    defer e.mu.unlock()
    let mutable valid = 0
    {
        let mutable i = 0
        while i < got as integer {
            let err2 = e.pe_int_to_ext(&ps[i], &s[i])
            if err2 != nil {
                if valid == 0 and err == nil {
                    err = err2
                }
                break
            }
            valid = i + 1
            i += 1
        }
    }
    return (valid, err)
}

//x:linkname putmsg cmd/vendor/golang.org/x/sys/unix.Putmsg
export function putmsg(fd: integer, mutable cl: [byte], mutable data: [byte], flags: integer) -> Error {
    let mutable clp: &Strbuf = nil
    let mutable datap: &Strbuf = nil
    if cl.length() > 0 {
        clp = &Strbuf { len: cl.length() as int32, buf: (&cl[0]) as unsafe::Pointer as &int8 }
    }
    if data.length() > 0 {
        datap = &Strbuf { len: data.length() as int32, buf: (&data[0]) as unsafe::Pointer as &int8 }
    }
    return putmsg_inner(fd, clp, datap, flags)
}

//x:linkname getmsg cmd/vendor/golang.org/x/sys/unix.Getmsg
export function getmsg(fd: integer, mutable cl: [byte], mutable data: [byte]) -> ([byte], [byte], integer, Error) {
    let mutable ret_cl: [byte] = nil
    let mutable ret_data: [byte] = nil
    let mutable flags: integer = 0
    let mutable err: Error = nil
    let mutable clp: &Strbuf = nil
    let mutable datap: &Strbuf = nil
    if cl.length() > 0 {
        clp = &Strbuf { maxlen: cl.length() as int32, buf: (&cl[0]) as unsafe::Pointer as &int8 }
    }
    if data.length() > 0 {
        datap = &Strbuf { maxlen: data.length() as int32, buf: (&data[0]) as unsafe::Pointer as &int8 }
    }
    {
        err = getmsg_inner(fd, clp, datap, &flags)
        if err != nil {
            return (nil, nil, 0, err)
        }
    }
    if cl.length() > 0 {
        ret_cl = cl[..<clp.len]
    }
    if data.length() > 0 {
        ret_data = data[..<datap.len]
    }
    return (ret_cl, ret_data, flags, nil)
}

//x:linkname ioctl_set_int_ret_int cmd/vendor/golang.org/x/sys/unix.IoctlSetIntRetInt
export function ioctl_set_int_ret_int(fd: integer, req: integer, arg: integer) -> (integer, Error) {
    return ioctl_ret(fd, req, arg as uintptr)
}

export function (mutable l: &Lifreq).set_name(name: string) -> Error {
    if name.length() >= l.name.length() {
        return fmt::errorf("name cannot be more than %d characters", l.name.length() - 1)
    }
    for (i, _) in name {
        l.name[i] = name[i] as int8
    }
    return nil
}

export function (mutable l: &Lifreq).set_lifru_int(d: integer) {
    *((&l.lifru[0]) as unsafe::Pointer as &integer) = d
}

export function (mutable l: &Lifreq).get_lifru_int() -> integer {
    return *((&l.lifru[0]) as unsafe::Pointer as &integer)
}

export function (mutable l: &Lifreq).set_lifru_uint(d: uint) {
    *((&l.lifru[0]) as unsafe::Pointer as &uint) = d
}

export function (mutable l: &Lifreq).get_lifru_uint() -> uint {
    return *((&l.lifru[0]) as unsafe::Pointer as &uint)
}

//x:linkname ioctl_lifreq cmd/vendor/golang.org/x/sys/unix.IoctlLifreq
export function ioctl_lifreq(fd: integer, req: integer, l: &Lifreq) -> Error {
    return ioctl_ptr(fd, req, l as unsafe::Pointer)
}

export function (mutable s: &Strioctl).set_int(mutable i: integer) {
    s.len = unsafe::sizeof(i) as int32
    s.dp = (&i) as unsafe::Pointer as &int8
}

//x:linkname ioctl_set_strioctl_ret_int cmd/vendor/golang.org/x/sys/unix.IoctlSetStrioctlRetInt
export function ioctl_set_strioctl_ret_int(fd: integer, req: integer, s: &Strioctl) -> (integer, Error) {
    return ioctl_ptr_ret(fd, req, s as unsafe::Pointer)
}

// Ucred is an opaque struct that holds user credentials.
export struct Ucred {
    ucred: uintptr,
}

//x:linkname ucred_finalizer cmd/vendor/golang.org/x/sys/unix.ucredFinalizer
// We need to ensure that ucredFree is called on the underlying ucred
// when the Ucred is garbage collected.
function ucred_finalizer(u: &Ucred) {
    ucred_free(u.ucred)
}

//x:linkname get_peer_ucred cmd/vendor/golang.org/x/sys/unix.GetPeerUcred
export function get_peer_ucred(fd: uintptr) -> (&Ucred, Error) {
    let mutable ucred: uintptr = 0
    let err = getpeerucred(fd, &ucred)
    if err != nil {
        return (nil, err)
    }
    let result = &Ucred { ucred: ucred }
    runtime::set_finalizer(result, ucred_finalizer)
    return (result, nil)
}

//x:linkname ucred_get cmd/vendor/golang.org/x/sys/unix.UcredGet
export function ucred_get(pid: integer) -> (&Ucred, Error) {
    let (ucred, err) = ucred_get_inner(pid)
    if err != nil {
        return (nil, err)
    }
    let result = &Ucred { ucred: ucred }
    runtime::set_finalizer(result, ucred_finalizer)
    return (result, nil)
}

export function (u: &Ucred).geteuid() -> integer {
    defer runtime::keep_alive(u)
    return ucred_geteuid(u.ucred)
}

export function (u: &Ucred).getruid() -> integer {
    defer runtime::keep_alive(u)
    return ucred_getruid(u.ucred)
}

export function (u: &Ucred).getsuid() -> integer {
    defer runtime::keep_alive(u)
    return ucred_getsuid(u.ucred)
}

export function (u: &Ucred).getegid() -> integer {
    defer runtime::keep_alive(u)
    return ucred_getegid(u.ucred)
}

export function (u: &Ucred).getrgid() -> integer {
    defer runtime::keep_alive(u)
    return ucred_getrgid(u.ucred)
}

export function (u: &Ucred).getsgid() -> integer {
    defer runtime::keep_alive(u)
    return ucred_getsgid(u.ucred)
}

export function (u: &Ucred).getpid() -> integer {
    defer runtime::keep_alive(u)
    return ucred_getpid(u.ucred)
}
