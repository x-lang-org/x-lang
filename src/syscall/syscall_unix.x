// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix

// Translated from go1.27.5 src/syscall/syscall_unix.go
module syscall

import errors as errorspkg
import internal.asan
import internal.bytealg
import internal.msan
import internal.oserror
import internal.race
import internal.strconv
import runtime
import sync as sync_pkg
import unsafe

//go:linkname stdin syscall.Stdin
export let mutable stdin = 0

//go:linkname stdout syscall.Stdout
export let mutable stdout = 1

//go:linkname stderr syscall.Stderr
export let mutable stderr = 2

const DARWIN64_BIT = (runtime::GOOS == "darwin" or runtime::GOOS == "ios") and SIZEOF_PTR == 8

const NETBSD32_BIT = runtime::GOOS == "netbsd" and SIZEOF_PTR == 4

// clen returns the index of the first NULL byte in n or n.length() if n contains no NULL byte.
function clen(n: [byte]) -> integer {
    {
        let i = bytealg::index_byte(n, 0)
        if i != -1 {
            return i
        }
    }
    return n.length()
}

struct Mmapper {
    export mutex: sync_pkg::Mutex,
    active: {&byte: [byte]},
    mmap_field: (uintptr, uintptr, integer, integer, integer, int64) -> (uintptr, Error),
    munmap_field: (uintptr, uintptr) -> Error,
}

export function (self_recv: &Mmapper).lock() {
    self_recv.mutex.lock()
}

export function (self_recv: &Mmapper).try_lock() -> boolean {
    return self_recv.mutex.try_lock()
}

export function (self_recv: &Mmapper).unlock() {
    self_recv.mutex.unlock()
}

export function (mutable m: &Mmapper).mmap(fd: integer, offset: int64, length: integer, prot: integer, flags: integer) -> ([byte], Error) {
    if length <= 0 {
        return (nil, EINVAL)
    }
    let (addr, errno) = m.mmap_field(0, length as uintptr, prot, flags, fd, offset)
    if errno != nil {
        return (nil, errno)
    }
    let mutable b = unsafe::slice(addr as unsafe::Pointer as &byte, length)
    let p = &b[b.capacity() - 1]
    m.mutex.lock()
    defer m.mutex.unlock()
    m.active[p] = b
    return (b, nil)
}

export function (mutable m: &Mmapper).munmap(mutable data: [byte]) -> Error {
    if data.length() == 0 or data.length() != data.capacity() {
        return EINVAL
    }
    let p = &data[data.capacity() - 1]
    m.mutex.lock()
    defer m.mutex.unlock()
    let mutable b = m.active[p]
    if b == nil or &b[0] != &data[0] {
        return EINVAL
    }
    {
        let errno = m.munmap_field((&b[0]) as unsafe::Pointer as uintptr, b.length() as uintptr)
        if errno != nil {
            return errno
        }
    }
    m.active.remove(p)
    return nil
}

// An Errno is an unsigned number describing an error condition.
// It implements the error interface. The zero Errno is by convention
// a non-error, so code to convert from Errno to error should use:
// err = nil
// if errno != 0 {
// err = errno
// }
// Errno values can be tested against error values using `errorspkg::is`.
// For example:
// _, _, err := syscall.Syscall(...)
// if errors.Is(err, fs.ErrNotExist) ...
export type Errno = uintptr

export function (e: Errno).error() -> string {
    if 0 <= e as integer and e as integer < errors.length() {
        let s = errors[e]
        if s != "" {
            return s
        }
    }
    return "errno " + strconv::itoa(e as integer)
}

export function (e: Errno).is(target: Error) -> boolean {
    when target is {
        oserror::err_permission => {
            return e == EACCES or e == EPERM
        }
        oserror::err_exist => {
            return e == EEXIST or e == ENOTEMPTY
        }
        oserror::err_not_exist => {
            return e == ENOENT
        }
        errorspkg::err_unsupported => {
            return e == ENOSYS or e == ENOTSUP or e == EOPNOTSUPP
        }
    }
    return false
}

export function (e: Errno).temporary() -> boolean {
    return e == EINTR or e == EMFILE or e == ENFILE or e.timeout()
}

export function (e: Errno).timeout() -> boolean {
    return e == EAGAIN or e == EWOULDBLOCK or e == ETIMEDOUT
}

//go:linkname err_eagain syscall.errEAGAIN
let err_eagain: Error = EAGAIN

//go:linkname err_einval syscall.errEINVAL
let err_einval: Error = EINVAL

//go:linkname err_enoent syscall.errENOENT
let err_enoent: Error = ENOENT

//go:linkname errno_err syscall.errnoErr
// errno_err returns common boxed Errno values, to prevent
// allocations at runtime.
function errno_err(e: Errno) -> Error {
    when e is {
        0 => {
            return nil
        }
        EAGAIN => {
            return err_eagain
        }
        EINVAL => {
            return err_einval
        }
        ENOENT => {
            return err_enoent
        }
    }
    return e
}

// A Signal is a number describing a process signal.
// It implements the [os.Signal] interface.
export type Signal = integer

export function (s: Signal).signal() {
}

export function (s: Signal).string() -> string {
    if 0 <= s and s as integer < signals.length() {
        let str = signals[s]
        if str != "" {
            return str
        }
    }
    return "signal " + strconv::itoa(s as integer)
}

//go:linkname read syscall.Read
export function read(fd: integer, mutable p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    (n, err) = read_inner(fd, p)
    if race::ENABLED {
        if n > 0 {
            race::write_range((&p[0]) as unsafe::Pointer, n)
        }
        if err == nil {
            race::acquire((&io_sync) as unsafe::Pointer)
        }
    }
    if msan::ENABLED and n > 0 {
        msan::write((&p[0]) as unsafe::Pointer, n as uintptr)
    }
    if asan::ENABLED and n > 0 {
        asan::write((&p[0]) as unsafe::Pointer, n as uintptr)
    }
    return (n, err)
}

//go:linkname write syscall.Write
export function write(fd: integer, mutable p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    if race::ENABLED {
        race::release_merge((&io_sync) as unsafe::Pointer)
    }
    if FAKETIME and (fd == 1 or fd == 2) {
        n = faketime_write(fd, p)
        if n < 0 {
            (n, err) = (0, errno_err((-n) as Errno))
        }
    } else {
        (n, err) = write_inner(fd, p)
    }
    if race::ENABLED and n > 0 {
        race::read_range((&p[0]) as unsafe::Pointer, n)
    }
    if msan::ENABLED and n > 0 {
        msan::read((&p[0]) as unsafe::Pointer, n as uintptr)
    }
    if asan::ENABLED and n > 0 {
        asan::read((&p[0]) as unsafe::Pointer, n as uintptr)
    }
    return (n, err)
}

//go:linkname pread syscall.Pread
export function pread(fd: integer, mutable p: [byte], offset: int64) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    (n, err) = pread_inner(fd, p, offset)
    if race::ENABLED {
        if n > 0 {
            race::write_range((&p[0]) as unsafe::Pointer, n)
        }
        if err == nil {
            race::acquire((&io_sync) as unsafe::Pointer)
        }
    }
    if msan::ENABLED and n > 0 {
        msan::write((&p[0]) as unsafe::Pointer, n as uintptr)
    }
    if asan::ENABLED and n > 0 {
        asan::write((&p[0]) as unsafe::Pointer, n as uintptr)
    }
    return (n, err)
}

//go:linkname pwrite syscall.Pwrite
export function pwrite(fd: integer, mutable p: [byte], offset: int64) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    if race::ENABLED {
        race::release_merge((&io_sync) as unsafe::Pointer)
    }
    (n, err) = pwrite_inner(fd, p, offset)
    if race::ENABLED and n > 0 {
        race::read_range((&p[0]) as unsafe::Pointer, n)
    }
    if msan::ENABLED and n > 0 {
        msan::read((&p[0]) as unsafe::Pointer, n as uintptr)
    }
    if asan::ENABLED and n > 0 {
        asan::read((&p[0]) as unsafe::Pointer, n as uintptr)
    }
    return (n, err)
}

//go:linkname socket_disable_i_pv6 syscall.SocketDisableIPv6
// For testing: clients can set this flag to force
// creation of IPv6 sockets to return `EAFNOSUPPORT`.
export let mutable socket_disable_i_pv6: boolean

export interface Sockaddr {
    private function sockaddr() -> (unsafe::Pointer, Socklen, Error)
}

export struct SockaddrInet4 {
    export port: integer,
    export addr: [byte; 4],
    raw: RawSockaddrInet4,
}

export struct SockaddrInet6 {
    export port: integer,
    export zone_id: uint32,
    export addr: [byte; 16],
    raw: RawSockaddrInet6,
}

export struct SockaddrUnix {
    export name: string,
    raw: RawSockaddrUnix,
}

//go:linkname bind syscall.Bind
export function bind(fd: integer, sa: Sockaddr) -> Error {
    let mutable err: Error = nil
    let mutable ptr: unsafe::Pointer = nil
    let mutable n: Socklen = 0
    (ptr, n, err) = sa.sockaddr()
    if err != nil {
        return err
    }
    return bind_inner(fd, ptr, n)
}

//go:linkname connect syscall.Connect
export function connect(fd: integer, sa: Sockaddr) -> Error {
    let mutable err: Error = nil
    let mutable ptr: unsafe::Pointer = nil
    let mutable n: Socklen = 0
    (ptr, n, err) = sa.sockaddr()
    if err != nil {
        return err
    }
    return connect_inner(fd, ptr, n)
}

//go:linkname getpeername syscall.Getpeername
export function getpeername(fd: integer) -> (Sockaddr, Error) {
    let sa: Sockaddr = nil
    let mutable err: Error = nil
    let mutable rsa = RawSockaddrAny {}
    let mutable len: Socklen = SIZEOF_SOCKADDR_ANY
    {
        err = getpeername_inner(fd, &rsa, &len)
        if err != nil {
            return (sa, err)
        }
    }
    return any_to_sockaddr(&rsa)
}

//go:linkname getsockopt_int syscall.GetsockoptInt
export function getsockopt_int(fd: integer, level: integer, opt: integer) -> (integer, Error) {
    let mutable err: Error = nil
    let mutable n: int32 = 0
    let mutable vallen = 4 as Socklen
    err = getsockopt(fd, level, opt, (&n) as unsafe::Pointer, &vallen)
    return (n as integer, err)
}

//go:linkname recvfrom syscall.Recvfrom
export function recvfrom(fd: integer, p: [byte], flags: integer) -> (integer, Sockaddr, Error) {
    let mutable n: integer = 0
    let mutable from: Sockaddr = nil
    let mutable err: Error = nil
    let mutable rsa = RawSockaddrAny {}
    let mutable len: Socklen = SIZEOF_SOCKADDR_ANY
    {
        (n, err) = recvfrom_inner(fd, p, flags, &rsa, &len)
        if err != nil {
            return (n, from, err)
        }
    }
    if rsa.addr.family != AF_UNSPEC {
        (from, err) = any_to_sockaddr(&rsa)
    }
    return (n, from, err)
}

//go:linkname recvfrom_inet4 syscall.recvfromInet4
function recvfrom_inet4(fd: integer, p: [byte], flags: integer, mutable from: &SockaddrInet4) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    let mutable rsa = RawSockaddrAny {}
    let mutable socklen: Socklen = SIZEOF_SOCKADDR_ANY
    {
        (n, err) = recvfrom_inner(fd, p, flags, &rsa, &socklen)
        if err != nil {
            return (n, err)
        }
    }
    let mutable pp = (&rsa) as unsafe::Pointer as &RawSockaddrInet4
    let port = (&pp.port) as unsafe::Pointer as &[byte; 2]
    from.port = ((port[0] as integer) << 8) + (port[1] as integer)
    from.addr = pp.addr
    return (n, err)
}

//go:linkname recvfrom_inet6 syscall.recvfromInet6
function recvfrom_inet6(fd: integer, p: [byte], flags: integer, mutable from: &SockaddrInet6) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    let mutable rsa = RawSockaddrAny {}
    let mutable socklen: Socklen = SIZEOF_SOCKADDR_ANY
    {
        (n, err) = recvfrom_inner(fd, p, flags, &rsa, &socklen)
        if err != nil {
            return (n, err)
        }
    }
    let mutable pp = (&rsa) as unsafe::Pointer as &RawSockaddrInet6
    let port = (&pp.port) as unsafe::Pointer as &[byte; 2]
    from.port = ((port[0] as integer) << 8) + (port[1] as integer)
    from.zone_id = pp.scope_id
    from.addr = pp.addr
    return (n, err)
}

//go:linkname recvmsg_inet4 syscall.recvmsgInet4
function recvmsg_inet4(fd: integer, p: [byte], oob: [byte], flags: integer, mutable from: &SockaddrInet4) -> (integer, integer, integer, Error) {
    let mutable n: integer = 0
    let mutable oobn: integer = 0
    let mutable recvflags: integer = 0
    let mutable err: Error = nil
    let mutable rsa = RawSockaddrAny {}
    (n, oobn, recvflags, err) = recvmsg_raw(fd, p, oob, flags, &rsa)
    if err != nil {
        return (n, oobn, recvflags, err)
    }
    let mutable pp = (&rsa) as unsafe::Pointer as &RawSockaddrInet4
    let port = (&pp.port) as unsafe::Pointer as &[byte; 2]
    from.port = ((port[0] as integer) << 8) + (port[1] as integer)
    from.addr = pp.addr
    return (n, oobn, recvflags, err)
}

//go:linkname recvmsg_inet6 syscall.recvmsgInet6
function recvmsg_inet6(fd: integer, p: [byte], oob: [byte], flags: integer, mutable from: &SockaddrInet6) -> (integer, integer, integer, Error) {
    let mutable n: integer = 0
    let mutable oobn: integer = 0
    let mutable recvflags: integer = 0
    let mutable err: Error = nil
    let mutable rsa = RawSockaddrAny {}
    (n, oobn, recvflags, err) = recvmsg_raw(fd, p, oob, flags, &rsa)
    if err != nil {
        return (n, oobn, recvflags, err)
    }
    let mutable pp = (&rsa) as unsafe::Pointer as &RawSockaddrInet6
    let port = (&pp.port) as unsafe::Pointer as &[byte; 2]
    from.port = ((port[0] as integer) << 8) + (port[1] as integer)
    from.zone_id = pp.scope_id
    from.addr = pp.addr
    return (n, oobn, recvflags, err)
}

//go:linkname recvmsg syscall.Recvmsg
export function recvmsg(fd: integer, p: [byte], oob: [byte], flags: integer) -> (integer, integer, integer, Sockaddr, Error) {
    let mutable n: integer = 0
    let mutable oobn: integer = 0
    let mutable recvflags: integer = 0
    let mutable from: Sockaddr = nil
    let mutable err: Error = nil
    let mutable rsa = RawSockaddrAny {}
    (n, oobn, recvflags, err) = recvmsg_raw(fd, p, oob, flags, &rsa)
    if err != nil {
        return (n, oobn, recvflags, from, err)
    }
    if rsa.addr.family != AF_UNSPEC {
        (from, err) = any_to_sockaddr(&rsa)
    }
    return (n, oobn, recvflags, from, err)
}

//go:linkname sendmsg syscall.Sendmsg
export function sendmsg(fd: integer, p: [byte], oob: [byte], to: Sockaddr, flags: integer) -> Error {
    let mutable err: Error = nil
    (_, err) = sendmsg_n(fd, p, oob, to, flags)
    return err
}

//go:linkname sendmsg_n syscall.SendmsgN
export function sendmsg_n(fd: integer, p: [byte], oob: [byte], to: Sockaddr, flags: integer) -> (integer, Error) {
    let mutable err: Error = nil
    let mutable ptr: unsafe::Pointer = nil
    let mutable salen: Socklen = 0
    if to != nil {
        (ptr, salen, err) = to.sockaddr()
        if err != nil {
            return (0, err)
        }
    }
    return sendmsg_n_inner(fd, p, oob, ptr, salen, flags)
}

//go:linkname sendmsg_n_inet4 syscall.sendmsgNInet4
function sendmsg_n_inet4(fd: integer, p: [byte], oob: [byte], mutable to: &SockaddrInet4, flags: integer) -> (integer, Error) {
    let mutable err: Error = nil
    let mutable ptr: unsafe::Pointer = nil
    let mutable salen: Socklen = 0
    if to != nil {
        (ptr, salen, err) = to.sockaddr()
        if err != nil {
            return (0, err)
        }
    }
    return sendmsg_n_inner(fd, p, oob, ptr, salen, flags)
}

//go:linkname sendmsg_n_inet6 syscall.sendmsgNInet6
function sendmsg_n_inet6(fd: integer, p: [byte], oob: [byte], mutable to: &SockaddrInet6, flags: integer) -> (integer, Error) {
    let mutable err: Error = nil
    let mutable ptr: unsafe::Pointer = nil
    let mutable salen: Socklen = 0
    if to != nil {
        (ptr, salen, err) = to.sockaddr()
        if err != nil {
            return (0, err)
        }
    }
    return sendmsg_n_inner(fd, p, oob, ptr, salen, flags)
}

//go:linkname sendto_inet4 syscall.sendtoInet4
function sendto_inet4(fd: integer, p: [byte], flags: integer, mutable to: &SockaddrInet4) -> Error {
    let mutable err: Error = nil
    let mutable ptr: unsafe::Pointer = nil
    let mutable n: Socklen = 0
    (ptr, n, err) = to.sockaddr()
    if err != nil {
        return err
    }
    return sendto_inner(fd, p, flags, ptr, n)
}

//go:linkname sendto_inet6 syscall.sendtoInet6
function sendto_inet6(fd: integer, p: [byte], flags: integer, mutable to: &SockaddrInet6) -> Error {
    let mutable err: Error = nil
    let mutable ptr: unsafe::Pointer = nil
    let mutable n: Socklen = 0
    (ptr, n, err) = to.sockaddr()
    if err != nil {
        return err
    }
    return sendto_inner(fd, p, flags, ptr, n)
}

//go:linkname sendto syscall.Sendto
export function sendto(fd: integer, p: [byte], flags: integer, to: Sockaddr) -> Error {
    let mutable err: Error = nil
    let mutable ptr: unsafe::Pointer = nil
    let mutable salen: Socklen = 0
    if to != nil {
        (ptr, salen, err) = to.sockaddr()
        if err != nil {
            return err
        }
    }
    return sendto_inner(fd, p, flags, ptr, salen)
}

//go:linkname setsockopt_byte syscall.SetsockoptByte
export function setsockopt_byte(fd: integer, level: integer, opt: integer, mutable value: byte) -> Error {
    return setsockopt(fd, level, opt, (&value) as unsafe::Pointer, 1)
}

//go:linkname setsockopt_int syscall.SetsockoptInt
export function setsockopt_int(fd: integer, level: integer, opt: integer, value: integer) -> Error {
    let mutable n = value as int32
    return setsockopt(fd, level, opt, (&n) as unsafe::Pointer, 4)
}

//go:linkname setsockopt_inet4_addr syscall.SetsockoptInet4Addr
export function setsockopt_inet4_addr(fd: integer, level: integer, opt: integer, mutable value: [byte; 4]) -> Error {
    return setsockopt(fd, level, opt, (&value[0]) as unsafe::Pointer, 4)
}

//go:linkname setsockopt_ip_mreq syscall.SetsockoptIPMreq
export function setsockopt_ip_mreq(fd: integer, level: integer, opt: integer, mreq: &IPMreq) -> Error {
    return setsockopt(fd, level, opt, mreq as unsafe::Pointer, SIZEOF_IP_MREQ)
}

//go:linkname setsockopt_i_pv6_mreq syscall.SetsockoptIPv6Mreq
export function setsockopt_i_pv6_mreq(fd: integer, level: integer, opt: integer, mreq: &IPv6Mreq) -> Error {
    return setsockopt(fd, level, opt, mreq as unsafe::Pointer, SIZEOF_I_PV6_MREQ)
}

//go:linkname setsockopt_icm_pv6_filter syscall.SetsockoptICMPv6Filter
export function setsockopt_icm_pv6_filter(fd: integer, level: integer, opt: integer, filter: &ICMPv6Filter) -> Error {
    return setsockopt(fd, level, opt, filter as unsafe::Pointer, SIZEOF_ICM_PV6_FILTER)
}

//go:linkname setsockopt_linger syscall.SetsockoptLinger
export function setsockopt_linger(fd: integer, level: integer, opt: integer, l: &Linger) -> Error {
    return setsockopt(fd, level, opt, l as unsafe::Pointer, SIZEOF_LINGER)
}

//go:linkname setsockopt_string syscall.SetsockoptString
export function setsockopt_string(fd: integer, level: integer, opt: integer, s: string) -> Error {
    let mutable p: unsafe::Pointer = nil
    if s.length() > 0 {
        p = (&(s as [byte])[0]) as unsafe::Pointer
    }
    return setsockopt(fd, level, opt, p, s.length() as uintptr)
}

//go:linkname setsockopt_timeval syscall.SetsockoptTimeval
export function setsockopt_timeval(fd: integer, level: integer, opt: integer, tv: &Timeval) -> Error {
    return setsockopt(fd, level, opt, tv as unsafe::Pointer, unsafe::sizeof(*tv))
}

//go:linkname socket syscall.Socket
export function socket(domain: integer, typ: integer, proto: integer) -> (integer, Error) {
    let mutable fd: integer = 0
    let mutable err: Error = nil
    if domain == AF_INET6 and socket_disable_i_pv6 {
        return (-1, EAFNOSUPPORT)
    }
    (fd, err) = socket_inner(domain, typ, proto)
    return (fd, err)
}

//go:linkname socketpair syscall.Socketpair
export function socketpair(domain: integer, typ: integer, proto: integer) -> ([integer; 2], Error) {
    let mutable fd: [integer; 2] = ([integer; 2])::zero()
    let mutable err: Error = nil
    let mutable fdx: [int32; 2] = ([int32; 2])::zero()
    err = socketpair_inner(domain, typ, proto, &fdx)
    if err == nil {
        fd[0] = fdx[0] as integer
        fd[1] = fdx[1] as integer
    }
    return (fd, err)
}

//go:linkname sendfile syscall.Sendfile
// sendfile copies up to count bytes from file descriptor infd to file descriptor outfd.
// It wraps the sendfile system call. The behavior varies by operating system,
// particularly regarding the offset argument and how partial writes are reported.
// On Linux, if offset is nil, Sendfile uses and updates the current file
// position of infd. If offset is non-nil, the current file position is
// unchanged, and the offset pointer is updated to reflect the bytes written.
// A non-nil error typically implies that no bytes were written.
// On BSD-derived systems (including macOS), if offset is nil, Sendfile panics.
// The offset argument is not updated by the system call; the caller must manually
// update the offset using the number of bytes written. These systems may
// return a non-zero byte count together with an error (for example, EAGAIN).
// For precise semantics, see the system documentation (e.g., man 2 sendfile).
export function sendfile(outfd: integer, infd: integer, offset: &int64, count: integer) -> (integer, Error) {
    if race::ENABLED {
        race::release_merge((&io_sync) as unsafe::Pointer)
    }
    return sendfile_inner(outfd, infd, offset, count)
}

//go:linkname io_sync syscall.ioSync
let mutable io_sync: int64
