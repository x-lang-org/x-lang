// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Linux system calls.
// This file is compiled as ordinary Go code,
// but it is also input to mksyscall,
// which parses the //sys lines and generates system call stubs.
// Note that sometimes we use a lowercase //sys name and
// wrap it in our own nicer implementation.

// Translated from go1.27.5 src/syscall/syscall_linux.go
module syscall

import internal.runtime.syscall.linux
import internal.strconv
import runtime
import slices
import unsafe

//go:linkname runtime_entersyscall runtime.entersyscall
extern function runtime_entersyscall()

//go:linkname runtime_exitsyscall runtime.exitsyscall
extern function runtime_exitsyscall()

//go:uintptrkeepalive
//go:nosplit
//go:norace
//go:linkname raw_syscall syscall.RawSyscall
export function raw_syscall(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr, Errno) {
    return raw_syscall6(trap, a1, a2, a3, 0, 0, 0)
}

//go:uintptrkeepalive
//go:nosplit
//go:norace
//go:linkname raw_syscall6 syscall.RawSyscall6
export function raw_syscall6(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, Errno) {
    let mutable r1: uintptr = 0
    let mutable r2: uintptr = 0
    let mutable err: Errno = 0
    let mutable errno: uintptr = 0
    (r1, r2, errno) = linux::syscall6(trap, a1, a2, a3, a4, a5, a6)
    err = errno as Errno
    return (r1, r2, err)
}

//go:uintptrkeepalive
//go:nosplit
//go:linkname syscall syscall.Syscall
export function syscall(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr, Errno) {
    let mutable r1: uintptr = 0
    let mutable r2: uintptr = 0
    let mutable err: Errno = 0
    runtime_entersyscall()
    (r1, r2, err) = raw_syscall6(trap, a1, a2, a3, 0, 0, 0)
    runtime_exitsyscall()
    return (r1, r2, err)
}

//go:uintptrkeepalive
//go:nosplit
//go:linkname syscall6 syscall.Syscall6
export function syscall6(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, Errno) {
    let mutable r1: uintptr = 0
    let mutable r2: uintptr = 0
    let mutable err: Errno = 0
    runtime_entersyscall()
    (r1, r2, err) = raw_syscall6(trap, a1, a2, a3, a4, a5, a6)
    runtime_exitsyscall()
    return (r1, r2, err)
}

//go:linkname raw_syscall_no_error syscall.rawSyscallNoError
extern function raw_syscall_no_error(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr)

//go:linkname raw_vfork_syscall syscall.rawVforkSyscall
extern function raw_vfork_syscall(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, Errno)

//go:linkname access syscall.Access
export function access(path: string, mode: uint32) -> Error {
    return faccessat(AT_FDCWD, path, mode, 0)
}

//go:linkname chmod syscall.Chmod
export function chmod(path: string, mode: uint32) -> Error {
    return fchmodat(AT_FDCWD, path, mode, 0)
}

//go:linkname chown syscall.Chown
export function chown(path: string, uid: integer, gid: integer) -> Error {
    return fchownat(AT_FDCWD, path, uid, gid, 0)
}

//go:linkname creat syscall.Creat
export function creat(path: string, mode: uint32) -> (integer, Error) {
    return open(path, O_CREAT | O_WRONLY | O_TRUNC, mode)
}

//go:linkname epoll_create syscall.EpollCreate
export function epoll_create(size: integer) -> (integer, Error) {
    if size <= 0 {
        return (-1, EINVAL)
    }
    return epoll_create1(0)
}

//go:linkname is_group_member syscall.isGroupMember
function is_group_member(gid: integer) -> boolean {
    let (groups, err) = getgroups()
    if err != nil {
        return false
    }
    return slices::contains(groups, gid)
}

//go:linkname is_cap_dac_override_set syscall.isCapDacOverrideSet
function is_cap_dac_override_set() -> boolean {
    const CAP_DAC_OVERRIDE = 1
    let mutable c = Caps {}
    c.hdr.version = LINUX_CAPABILITY_VERSION_3
    let (_, _, err) = raw_syscall(SYS_CAPGET, (&c.hdr) as unsafe::Pointer as uintptr, (&c.data[0]) as unsafe::Pointer as uintptr, 0)
    return err == 0 and c.data[0].effective & cap_to_mask(CAP_DAC_OVERRIDE) != 0
}

//go:linkname faccessat syscall.Faccessat
export function faccessat(dirfd: integer, path: string, mutable mode: uint32, flags: integer) -> Error {
    if flags == 0 {
        return faccessat_inner(dirfd, path, mode)
    }
    if runtime::GOOS != "android" {
        {
            let err = faccessat2(dirfd, path, mode, flags)
            if err != ENOSYS and err != EPERM {
                return err
            }
        }
    }
    if flags & ~(AT_SYMLINK_NOFOLLOW | AT_EACCESS) != 0 {
        return EINVAL
    }
    let mutable st = Stat_t {}
    {
        let err = fstatat(dirfd, path, &st, flags & AT_SYMLINK_NOFOLLOW)
        if err != nil {
            return err
        }
    }
    mode &= 7
    if mode == 0 {
        return nil
    }
    let mutable uid: integer = 0
    if flags & AT_EACCESS != 0 {
        uid = geteuid()
        if uid != 0 and is_cap_dac_override_set() {
            uid = 0
        }
    } else {
        uid = getuid()
    }
    if uid == 0 {
        if mode & 1 == 0 {
            return nil
        }
        if st.mode & 0o111 != 0 {
            return nil
        }
        return EACCES
    }
    let mutable fmode: uint32 = 0
    if uid as uint32 == st.uid {
        fmode = (st.mode >> 6) & 7
    } else {
        let mutable gid: integer = 0
        if flags & AT_EACCESS != 0 {
            gid = getegid()
        } else {
            gid = getgid()
        }
        if gid as uint32 == st.gid or is_group_member(st.gid as integer) {
            fmode = (st.mode >> 3) & 7
        } else {
            fmode = st.mode & 7
        }
    }
    if fmode & mode == mode {
        return nil
    }
    return EACCES
}

//go:linkname fchmodat syscall.Fchmodat
export function fchmodat(dirfd: integer, path: string, mode: uint32, flags: integer) -> Error {
    if flags != 0 {
        let err = fchmodat2(dirfd, path, mode, flags)
        if err == ENOSYS {
            if flags & ~(AT_SYMLINK_NOFOLLOW | AT_EMPTY_PATH) != 0 {
                return EINVAL
            } else if flags & (AT_SYMLINK_NOFOLLOW | AT_EMPTY_PATH) != 0 {
                return EOPNOTSUPP
            }
        }
        return err
    }
    return fchmodat_inner(dirfd, path, mode)
}

//go:linkname link syscall.Link
export function link(oldpath: string, newpath: string) -> Error {
    return linkat(AT_FDCWD, oldpath, AT_FDCWD, newpath, 0)
}

//go:linkname mkdir syscall.Mkdir
export function mkdir(path: string, mode: uint32) -> Error {
    return mkdirat(AT_FDCWD, path, mode)
}

//go:linkname mknod syscall.Mknod
export function mknod(path: string, mode: uint32, dev: integer) -> Error {
    return mknodat(AT_FDCWD, path, mode, dev)
}

//go:linkname open syscall.Open
export function open(path: string, mode: integer, perm: uint32) -> (integer, Error) {
    return openat_inner(AT_FDCWD, path, mode | O_LARGEFILE, perm)
}

//go:linkname openat syscall.Openat
export function openat(dirfd: integer, path: string, flags: integer, mode: uint32) -> (integer, Error) {
    return openat_inner(dirfd, path, flags | O_LARGEFILE, mode)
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

//go:linkname readlink syscall.Readlink
export function readlink(path: string, buf: [byte]) -> (integer, Error) {
    return readlinkat(AT_FDCWD, path, buf)
}

//go:linkname rename syscall.Rename
export function rename(oldpath: string, newpath: string) -> Error {
    return renameat(AT_FDCWD, oldpath, AT_FDCWD, newpath)
}

//go:linkname rmdir syscall.Rmdir
export function rmdir(path: string) -> Error {
    return unlinkat_inner(AT_FDCWD, path, AT_REMOVEDIR)
}

//go:linkname symlink syscall.Symlink
export function symlink(oldpath: string, newpath: string) -> Error {
    return symlinkat(oldpath, AT_FDCWD, newpath)
}

//go:linkname unlink syscall.Unlink
export function unlink(path: string) -> Error {
    return unlinkat_inner(AT_FDCWD, path, 0)
}

//go:linkname unlinkat syscall.Unlinkat
export function unlinkat(dirfd: integer, path: string) -> Error {
    return unlinkat_inner(dirfd, path, 0)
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

//go:linkname futimesat syscall.Futimesat
export function futimesat(dirfd: integer, path: string, mutable tv: [Timeval]) -> Error {
    if tv.length() != 2 {
        return EINVAL
    }
    return futimesat_inner(dirfd, path, (&tv[0]) as unsafe::Pointer as &[Timeval; 2])
}

//go:linkname futimes syscall.Futimes
export function futimes(fd: integer, tv: [Timeval]) -> Error {
    return utimes("/proc/self/fd/" + strconv::itoa(fd), tv)
}

export const IMPLEMENTS_GETWD = true

//go:linkname getwd syscall.Getwd
export function getwd() -> (string, Error) {
    let mutable err: Error = nil
    let buf: [byte; PATH_MAX] = ([byte; 4096])::zero()
    let mutable n: integer = 0
    (n, err) = getcwd(buf[0..])
    if err != nil {
        return ("", err)
    }
    if n < 1 or n > buf.length() or buf[n - 1] != 0 {
        return ("", EINVAL)
    }
    if buf[0] != '/' {
        return ("", ENOENT)
    }
    return (buf[0..<n - 1] as string, nil)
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
    if n < 0 or n > 1 << 20 {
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

let mutable cgo_libc_setgroups: unsafe::Pointer

//go:linkname setgroups syscall.Setgroups
export function setgroups(gids: [integer]) -> Error {
    let mutable err: Error = nil
    let n = gids.length() as uintptr
    if n == 0 {
        if cgo_libc_setgroups == nil {
            {
                let (_, _, e1) = all_threads_syscall(SYS_SETGROUPS_inner, 0, 0, 0)
                if e1 != 0 {
                    err = errno_err(e1)
                }
            }
            return err
        }
        {
            let ret = cgocaller(cgo_libc_setgroups, 0, 0)
            if ret != 0 {
                err = errno_err(ret as Errno)
            }
        }
        return err
    }
    let mutable a = ([Gid_t])::with_length(gids.length())
    for (i, v) in gids {
        a[i] = v as Gid_t
    }
    if cgo_libc_setgroups == nil {
        {
            let (_, _, e1) = all_threads_syscall(SYS_SETGROUPS_inner, n, (&a[0]) as unsafe::Pointer as uintptr, 0)
            if e1 != 0 {
                err = errno_err(e1)
            }
        }
        return err
    }
    {
        let ret = cgocaller(cgo_libc_setgroups, n, (&a[0]) as unsafe::Pointer as uintptr)
        if ret != 0 {
            err = errno_err(ret as Errno)
        }
    }
    return err
}

export type WaitStatus = uint32

const MASK = 0x7F

const CORE = 0x80

const EXITED = 0x00

const STOPPED = 0x7F

const SHIFT = 8

export function (w: WaitStatus).exited() -> boolean {
    return w & MASK == EXITED
}

export function (w: WaitStatus).signaled() -> boolean {
    return w & MASK != STOPPED and w & MASK != EXITED
}

export function (w: WaitStatus).stopped() -> boolean {
    return w & 0xFF == STOPPED
}

export function (w: WaitStatus).continued() -> boolean {
    return w == 0xFFFF
}

export function (w: WaitStatus).core_dump() -> boolean {
    return w.signaled() and w & CORE != 0
}

export function (w: WaitStatus).exit_status() -> integer {
    if not w.exited() {
        return -1
    }
    return ((w >> SHIFT) as integer) & 0xFF
}

export function (w: WaitStatus).signal() -> Signal {
    if not w.signaled() {
        return -1
    }
    return (w & MASK) as Signal
}

export function (w: WaitStatus).stop_signal() -> Signal {
    if not w.stopped() {
        return -1
    }
    return ((w >> SHIFT) as Signal) & 0xFF
}

export function (w: WaitStatus).trap_cause() -> integer {
    if w.stop_signal() != SIGTRAP {
        return -1
    }
    return ((w >> SHIFT) as integer) >> 8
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

//go:linkname mkfifo syscall.Mkfifo
export function mkfifo(path: string, mode: uint32) -> Error {
    return mknod(path, mode | S_IFIFO, 0)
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
    let is_abstract = n > 0 and (name[0] == '@' or name[0] == '\x00')
    if n == sa.raw.path.length() and not is_abstract {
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
    let mutable sl = (2 + n) as Socklen
    if is_abstract {
        sa.raw.path[0] = 0
    } else if n > 0 {
        sl += 1
    }
    return ((&sa.raw) as unsafe::Pointer, sl, nil)
}

export struct SockaddrLinklayer {
    export protocol: uint16,
    export ifindex: integer,
    export hatype: uint16,
    export pkttype: uint8,
    export halen: uint8,
    export addr: [byte; 8],
    raw: RawSockaddrLinklayer,
}

function (mutable sa: &SockaddrLinklayer).sockaddr() -> (unsafe::Pointer, Socklen, Error) {
    if sa.ifindex < 0 or sa.ifindex > 0x7fffffff {
        return (nil, 0, EINVAL)
    }
    sa.raw.family = AF_PACKET
    sa.raw.protocol = sa.protocol
    sa.raw.ifindex = sa.ifindex as int32
    sa.raw.hatype = sa.hatype
    sa.raw.pkttype = sa.pkttype
    sa.raw.halen = sa.halen
    sa.raw.addr = sa.addr
    return ((&sa.raw) as unsafe::Pointer, SIZEOF_SOCKADDR_LINKLAYER, nil)
}

export struct SockaddrNetlink {
    export family: uint16,
    export pad: uint16,
    export pid: uint32,
    export groups: uint32,
    raw: RawSockaddrNetlink,
}

function (mutable sa: &SockaddrNetlink).sockaddr() -> (unsafe::Pointer, Socklen, Error) {
    sa.raw.family = AF_NETLINK
    sa.raw.pad = sa.pad
    sa.raw.pid = sa.pid
    sa.raw.groups = sa.groups
    return ((&sa.raw) as unsafe::Pointer, SIZEOF_SOCKADDR_NETLINK, nil)
}

//go:linkname any_to_sockaddr syscall.anyToSockaddr
function any_to_sockaddr(rsa: &RawSockaddrAny) -> (Sockaddr, Error) {
    when rsa.addr.family is {
        AF_NETLINK => {
            let pp = rsa as unsafe::Pointer as &RawSockaddrNetlink
            let mutable sa = &SockaddrNetlink {}
            sa.family = pp.family
            sa.pad = pp.pad
            sa.pid = pp.pid
            sa.groups = pp.groups
            return (sa, nil)
        }
        AF_PACKET => {
            let pp = rsa as unsafe::Pointer as &RawSockaddrLinklayer
            let mutable sa = &SockaddrLinklayer {}
            sa.protocol = pp.protocol
            sa.ifindex = pp.ifindex as integer
            sa.hatype = pp.hatype
            sa.pkttype = pp.pkttype
            sa.halen = pp.halen
            sa.addr = pp.addr
            return (sa, nil)
        }
        AF_UNIX => {
            let mutable pp = rsa as unsafe::Pointer as &RawSockaddrUnix
            let mutable sa = &SockaddrUnix {}
            if pp.path[0] == 0 {
                pp.path[0] = '@'
            }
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
    return accept4(fd, 0)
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

//go:linkname getsockopt_ip_mreqn syscall.GetsockoptIPMreqn
export function getsockopt_ip_mreqn(fd: integer, level: integer, opt: integer) -> (&IPMreqn, Error) {
    let mutable value = IPMreqn {}
    let mutable vallen = SIZEOF_IP_MREQN as Socklen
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

//go:linkname getsockopt_ucred syscall.GetsockoptUcred
export function getsockopt_ucred(fd: integer, level: integer, opt: integer) -> (&Ucred, Error) {
    let mutable value = Ucred {}
    let mutable vallen = SIZEOF_UCRED as Socklen
    let err = getsockopt(fd, level, opt, (&value) as unsafe::Pointer, &vallen)
    return (&value, err)
}

//go:linkname setsockopt_ip_mreqn syscall.SetsockoptIPMreqn
export function setsockopt_ip_mreqn(fd: integer, level: integer, opt: integer, mreq: &IPMreqn) -> Error {
    return setsockopt(fd, level, opt, mreq as unsafe::Pointer, unsafe::sizeof(*mreq))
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
            let mutable sock_type: integer = 0
            (sock_type, err) = getsockopt_int(fd, SOL_SOCKET, SO_TYPE)
            if err != nil {
                return (n, oobn, recvflags, err)
            }
            if sock_type != SOCK_DGRAM {
                iov.base = &dummy
                iov.set_len(1)
            }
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
            let mutable sock_type: integer = 0
            (sock_type, err) = getsockopt_int(fd, SOL_SOCKET, SO_TYPE)
            if err != nil {
                return (0, err)
            }
            if sock_type != SOCK_DGRAM {
                iov.base = &dummy
                iov.set_len(1)
            }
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

//go:linkname bind_to_device syscall.BindToDevice
// bind_to_device binds the socket associated with fd to device.
export function bind_to_device(fd: integer, device: string) -> Error {
    return setsockopt_string(fd, SOL_SOCKET, SO_BINDTODEVICE, device)
}

//go:linkname ptrace_peek syscall.ptracePeek
function ptrace_peek(req: integer, pid: integer, addr: uintptr, mutable out: [byte]) -> (integer, Error) {
    let mutable err: Error = nil
    let mutable buf: [byte; SIZEOF_PTR] = ([byte; 8])::zero()
    let mutable n = 0
    if addr % SIZEOF_PTR != 0 {
        err = ptrace_ptr(req, pid, addr - addr % SIZEOF_PTR, (&buf[0]) as unsafe::Pointer)
        if err != nil {
            return (0, err)
        }
        n += out.copy_from(buf[addr % SIZEOF_PTR..])
        out = out[n..]
    }
    while out.length() > 0 {
        err = ptrace_ptr(req, pid, addr + (n as uintptr), (&buf[0]) as unsafe::Pointer)
        if err != nil {
            return (n, err)
        }
        let copied = out.copy_from(buf[0..])
        n += copied
        out = out[copied..]
    }
    return (n, nil)
}

//go:linkname ptrace_peek_text syscall.PtracePeekText
export function ptrace_peek_text(pid: integer, addr: uintptr, out: [byte]) -> (integer, Error) {
    return ptrace_peek(PTRACE_PEEKTEXT, pid, addr, out)
}

//go:linkname ptrace_peek_data syscall.PtracePeekData
export function ptrace_peek_data(pid: integer, addr: uintptr, out: [byte]) -> (integer, Error) {
    return ptrace_peek(PTRACE_PEEKDATA, pid, addr, out)
}

//go:linkname ptrace_poke syscall.ptracePoke
function ptrace_poke(poke_req: integer, peek_req: integer, pid: integer, addr: uintptr, mutable data: [byte]) -> (integer, Error) {
    let mutable err: Error = nil
    let mutable n = 0
    if addr % SIZEOF_PTR != 0 {
        let mutable buf: [byte; SIZEOF_PTR] = ([byte; 8])::zero()
        err = ptrace_ptr(peek_req, pid, addr - addr % SIZEOF_PTR, (&buf[0]) as unsafe::Pointer)
        if err != nil {
            return (0, err)
        }
        n += buf[addr % SIZEOF_PTR..].copy_from(data)
        let word = *((&buf[0]) as unsafe::Pointer as &uintptr)
        err = ptrace(poke_req, pid, addr - addr % SIZEOF_PTR, word)
        if err != nil {
            return (0, err)
        }
        data = data[n..]
    }
    while data.length() > SIZEOF_PTR {
        let word = *((&data[0]) as unsafe::Pointer as &uintptr)
        err = ptrace(poke_req, pid, addr + (n as uintptr), word)
        if err != nil {
            return (n, err)
        }
        n += SIZEOF_PTR
        data = data[SIZEOF_PTR..]
    }
    if data.length() > 0 {
        let mutable buf: [byte; SIZEOF_PTR] = ([byte; 8])::zero()
        err = ptrace_ptr(peek_req, pid, addr + (n as uintptr), (&buf[0]) as unsafe::Pointer)
        if err != nil {
            return (n, err)
        }
        buf[0..].copy_from(data)
        let word = *((&buf[0]) as unsafe::Pointer as &uintptr)
        err = ptrace(poke_req, pid, addr + (n as uintptr), word)
        if err != nil {
            return (n, err)
        }
        n += data.length()
    }
    return (n, nil)
}

//go:linkname ptrace_poke_text syscall.PtracePokeText
export function ptrace_poke_text(pid: integer, addr: uintptr, data: [byte]) -> (integer, Error) {
    return ptrace_poke(PTRACE_POKETEXT, PTRACE_PEEKTEXT, pid, addr, data)
}

//go:linkname ptrace_poke_data syscall.PtracePokeData
export function ptrace_poke_data(pid: integer, addr: uintptr, data: [byte]) -> (integer, Error) {
    return ptrace_poke(PTRACE_POKEDATA, PTRACE_PEEKDATA, pid, addr, data)
}

const NT_PRSTATUS = 1

//go:linkname ptrace_get_regs syscall.PtraceGetRegs
export function ptrace_get_regs(pid: integer, regsout: &PtraceRegs) -> Error {
    let mutable iov = Iovec {}
    iov.base = regsout as unsafe::Pointer as &byte
    iov.set_len(unsafe::sizeof(*regsout) as integer)
    return ptrace_ptr(PTRACE_GETREGSET, pid, NT_PRSTATUS as uintptr, (&iov) as unsafe::Pointer)
}

//go:linkname ptrace_set_regs syscall.PtraceSetRegs
export function ptrace_set_regs(pid: integer, regs: &PtraceRegs) -> Error {
    let mutable iov = Iovec {}
    iov.base = regs as unsafe::Pointer as &byte
    iov.set_len(unsafe::sizeof(*regs) as integer)
    return ptrace_ptr(PTRACE_SETREGSET, pid, NT_PRSTATUS as uintptr, (&iov) as unsafe::Pointer)
}

//go:linkname ptrace_set_options syscall.PtraceSetOptions
export function ptrace_set_options(pid: integer, options: integer) -> Error {
    return ptrace(PTRACE_SETOPTIONS, pid, 0, options as uintptr)
}

//go:linkname ptrace_get_event_msg syscall.PtraceGetEventMsg
export function ptrace_get_event_msg(pid: integer) -> (uint, Error) {
    let mutable msg: uint = 0
    let mutable err: Error = nil
    let mutable data: C_long = 0
    err = ptrace_ptr(PTRACE_GETEVENTMSG, pid, 0, (&data) as unsafe::Pointer)
    msg = data as uint
    return (msg, err)
}

//go:linkname ptrace_cont syscall.PtraceCont
export function ptrace_cont(pid: integer, signal: integer) -> Error {
    return ptrace(PTRACE_CONT, pid, 0, signal as uintptr)
}

//go:linkname ptrace_syscall syscall.PtraceSyscall
export function ptrace_syscall(pid: integer, signal: integer) -> Error {
    return ptrace(PTRACE_SYSCALL, pid, 0, signal as uintptr)
}

//go:linkname ptrace_single_step syscall.PtraceSingleStep
export function ptrace_single_step(pid: integer) -> Error {
    return ptrace(PTRACE_SINGLESTEP, pid, 0, 0)
}

//go:linkname ptrace_attach syscall.PtraceAttach
export function ptrace_attach(pid: integer) -> Error {
    return ptrace(PTRACE_ATTACH, pid, 0, 0)
}

//go:linkname ptrace_detach syscall.PtraceDetach
export function ptrace_detach(pid: integer) -> Error {
    return ptrace(PTRACE_DETACH, pid, 0, 0)
}

//go:linkname reboot syscall.Reboot
export function reboot(cmd: integer) -> Error {
    return reboot_inner(LINUX_REBOOT_MAGIC1, LINUX_REBOOT_MAGIC2, cmd, "")
}

//go:linkname read_dirent syscall.ReadDirent
export function read_dirent(fd: integer, buf: [byte]) -> (integer, Error) {
    return getdents(fd, buf)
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

//go:linkname mount syscall.Mount
export function mount(source: string, target: string, fstype: string, flags: uintptr, data: string) -> Error {
    let mutable err: Error = nil
    if data == "" {
        return mount_inner(source, target, fstype, flags, nil)
    }
    let mutable datap: &byte = nil
    (datap, err) = byte_ptr_from_string(data)
    if err != nil {
        return err
    }
    return mount_inner(source, target, fstype, flags, datap)
}

//go:linkname getpgrp syscall.Getpgrp
export function getpgrp() -> integer {
    let mutable pid: integer = 0
    (pid, _) = getpgid(0)
    return pid
}

//go:linkname runtime_do_all_threads_syscall syscall.runtime_doAllThreadsSyscall
// Provided by runtime.syscall_runtime_doAllThreadsSyscall which stops the
// world and invokes the syscall on each OS thread. Once this function returns,
// all threads are in sync.
//go:uintptrescapes
extern function runtime_do_all_threads_syscall(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, uintptr)

//go:linkname all_threads_syscall syscall.AllThreadsSyscall
// all_threads_syscall performs a syscall on each OS thread of the Go
// runtime. It first invokes the syscall on one thread. Should that
// invocation fail, it returns immediately with the error status.
// Otherwise, it invokes the syscall on all of the remaining threads
// in parallel. It will terminate the program if it observes any
// invoked syscall's return value differs from that of the first
// invocation.
// AllThreadsSyscall is intended for emulating simultaneous
// process-wide state changes that require consistently modifying
// per-thread state of the Go runtime.
// AllThreadsSyscall is unaware of any threads that are launched
// explicitly by cgo linked code, so the function always returns
// `ENOTSUP` in binaries that use cgo.
//go:uintptrescapes
export function all_threads_syscall(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr, Errno) {
    let mutable r1: uintptr = 0
    let mutable r2: uintptr = 0
    if cgo_libc_setegid != nil {
        return (MINUS1, MINUS1, ENOTSUP)
    }
    let mutable errno: uintptr = 0
    (r1, r2, errno) = runtime_do_all_threads_syscall(trap, a1, a2, a3, 0, 0, 0)
    return (r1, r2, errno as Errno)
}

//go:linkname all_threads_syscall6 syscall.AllThreadsSyscall6
// all_threads_syscall6 is like `all_threads_syscall`, but extended to six
// arguments.
//go:uintptrescapes
export function all_threads_syscall6(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, Errno) {
    let mutable r1: uintptr = 0
    let mutable r2: uintptr = 0
    if cgo_libc_setegid != nil {
        return (MINUS1, MINUS1, ENOTSUP)
    }
    let mutable errno: uintptr = 0
    (r1, r2, errno) = runtime_do_all_threads_syscall(trap, a1, a2, a3, a4, a5, a6)
    return (r1, r2, errno as Errno)
}

// linked by runtime.cgocall.go
//go:uintptrescapes
extern function cgocaller(_: unsafe::Pointer, _: [uintptr]...) -> uintptr

let mutable cgo_libc_setegid: unsafe::Pointer

const MINUS1 = ~(0 as uintptr)

//go:linkname setegid syscall.Setegid
export function setegid(egid: integer) -> Error {
    let mutable err: Error = nil
    if cgo_libc_setegid == nil {
        {
            let (_, _, e1) = all_threads_syscall(SYS_SETRESGID, MINUS1, egid as uintptr, MINUS1)
            if e1 != 0 {
                err = errno_err(e1)
            }
        }
    } else {
        {
            let ret = cgocaller(cgo_libc_setegid, egid as uintptr)
            if ret != 0 {
                err = errno_err(ret as Errno)
            }
        }
    }
    return err
}

let mutable cgo_libc_seteuid: unsafe::Pointer

//go:linkname seteuid syscall.Seteuid
export function seteuid(euid: integer) -> Error {
    let mutable err: Error = nil
    if cgo_libc_seteuid == nil {
        {
            let (_, _, e1) = all_threads_syscall(SYS_SETRESUID, MINUS1, euid as uintptr, MINUS1)
            if e1 != 0 {
                err = errno_err(e1)
            }
        }
    } else {
        {
            let ret = cgocaller(cgo_libc_seteuid, euid as uintptr)
            if ret != 0 {
                err = errno_err(ret as Errno)
            }
        }
    }
    return err
}

let mutable cgo_libc_setgid: unsafe::Pointer

//go:linkname setgid syscall.Setgid
export function setgid(gid: integer) -> Error {
    let mutable err: Error = nil
    if cgo_libc_setgid == nil {
        {
            let (_, _, e1) = all_threads_syscall(SYS_SETGID_inner, gid as uintptr, 0, 0)
            if e1 != 0 {
                err = errno_err(e1)
            }
        }
    } else {
        {
            let ret = cgocaller(cgo_libc_setgid, gid as uintptr)
            if ret != 0 {
                err = errno_err(ret as Errno)
            }
        }
    }
    return err
}

let mutable cgo_libc_setregid: unsafe::Pointer

//go:linkname setregid syscall.Setregid
export function setregid(rgid: integer, egid: integer) -> Error {
    let mutable err: Error = nil
    if cgo_libc_setregid == nil {
        {
            let (_, _, e1) = all_threads_syscall(SYS_SETREGID_inner, rgid as uintptr, egid as uintptr, 0)
            if e1 != 0 {
                err = errno_err(e1)
            }
        }
    } else {
        {
            let ret = cgocaller(cgo_libc_setregid, rgid as uintptr, egid as uintptr)
            if ret != 0 {
                err = errno_err(ret as Errno)
            }
        }
    }
    return err
}

let mutable cgo_libc_setresgid: unsafe::Pointer

//go:linkname setresgid syscall.Setresgid
export function setresgid(rgid: integer, egid: integer, sgid: integer) -> Error {
    let mutable err: Error = nil
    if cgo_libc_setresgid == nil {
        {
            let (_, _, e1) = all_threads_syscall(SYS_SETRESGID_inner, rgid as uintptr, egid as uintptr, sgid as uintptr)
            if e1 != 0 {
                err = errno_err(e1)
            }
        }
    } else {
        {
            let ret = cgocaller(cgo_libc_setresgid, rgid as uintptr, egid as uintptr, sgid as uintptr)
            if ret != 0 {
                err = errno_err(ret as Errno)
            }
        }
    }
    return err
}

let mutable cgo_libc_setresuid: unsafe::Pointer

//go:linkname setresuid syscall.Setresuid
export function setresuid(ruid: integer, euid: integer, suid: integer) -> Error {
    let mutable err: Error = nil
    if cgo_libc_setresuid == nil {
        {
            let (_, _, e1) = all_threads_syscall(SYS_SETRESUID_inner, ruid as uintptr, euid as uintptr, suid as uintptr)
            if e1 != 0 {
                err = errno_err(e1)
            }
        }
    } else {
        {
            let ret = cgocaller(cgo_libc_setresuid, ruid as uintptr, euid as uintptr, suid as uintptr)
            if ret != 0 {
                err = errno_err(ret as Errno)
            }
        }
    }
    return err
}

let mutable cgo_libc_setreuid: unsafe::Pointer

//go:linkname setreuid syscall.Setreuid
export function setreuid(ruid: integer, euid: integer) -> Error {
    let mutable err: Error = nil
    if cgo_libc_setreuid == nil {
        {
            let (_, _, e1) = all_threads_syscall(SYS_SETREUID_inner, ruid as uintptr, euid as uintptr, 0)
            if e1 != 0 {
                err = errno_err(e1)
            }
        }
    } else {
        {
            let ret = cgocaller(cgo_libc_setreuid, ruid as uintptr, euid as uintptr)
            if ret != 0 {
                err = errno_err(ret as Errno)
            }
        }
    }
    return err
}

let mutable cgo_libc_setuid: unsafe::Pointer

//go:linkname setuid syscall.Setuid
export function setuid(uid: integer) -> Error {
    let mutable err: Error = nil
    if cgo_libc_setuid == nil {
        {
            let (_, _, e1) = all_threads_syscall(SYS_SETUID_inner, uid as uintptr, 0, 0)
            if e1 != 0 {
                err = errno_err(e1)
            }
        }
    } else {
        {
            let ret = cgocaller(cgo_libc_setuid, uid as uintptr)
            if ret != 0 {
                err = errno_err(ret as Errno)
            }
        }
    }
    return err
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

//go:linkname getrlimit syscall.Getrlimit
export function getrlimit(resource: integer, rlim: &Rlimit) -> Error {
    return prlimit1(0, resource, nil, rlim)
}

//go:linkname setrlimit_inner syscall.setrlimit
// setrlimit_inner sets a resource limit.
// The Setrlimit function is in rlimit.go, and calls this one.
function setrlimit_inner(resource: integer, rlim: &Rlimit) -> Error {
    return prlimit1(0, resource, rlim, nil)
}

// prlimit changes a resource limit. We use a single definition so that
// we can tell StartProcess to not restore the original NOFILE limit.
// golang.org/x/sys linknames prlimit.
// Do not remove or change the type signature.
//go:linkname prlimit syscall.prlimit
function prlimit(pid: integer, resource: integer, newlimit: &Rlimit, old: &Rlimit) -> Error {
    let mutable err: Error = nil
    err = prlimit1(pid, resource, newlimit, old)
    if err == nil and newlimit != nil and resource == RLIMIT_NOFILE and (pid == 0 or pid == getpid()) {
        orig_rlimit_nofile.store(nil)
    }
    return err
}
