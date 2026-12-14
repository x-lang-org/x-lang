// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build aix || darwin || dragonfly || freebsd || linux || netbsd || openbsd || solaris

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/sys/unix/syscall_unix.go
module unix

import bytes
import sort
import sync as sync_pkg
import syscall
import unsafe

//go:linkname stdin golang.org/x/sys/unix.Stdin
export let mutable stdin = 0

//go:linkname stdout golang.org/x/sys/unix.Stdout
export let mutable stdout = 1

//go:linkname stderr golang.org/x/sys/unix.Stderr
export let mutable stderr = 2

//go:linkname err_eagain golang.org/x/sys/unix.errEAGAIN
let err_eagain: Error = syscall::EAGAIN

//go:linkname err_einval golang.org/x/sys/unix.errEINVAL
let err_einval: Error = syscall::EINVAL

//go:linkname err_enoent golang.org/x/sys/unix.errENOENT
let err_enoent: Error = syscall::ENOENT

//go:linkname signal_name_map_once golang.org/x/sys/unix.signalNameMapOnce
let mutable signal_name_map_once: sync_pkg::Once

//go:linkname signal_name_map golang.org/x/sys/unix.signalNameMap
let mutable signal_name_map: {string: syscall::Signal}

//go:linkname errno_err golang.org/x/sys/unix.errnoErr
// errno_err returns common boxed Errno values, to prevent
// allocations at runtime.
function errno_err(e: syscall::Errno) -> Error {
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

//go:linkname errno_name golang.org/x/sys/unix.ErrnoName
// errno_name returns the error name for error number e.
export function errno_name(e: syscall::Errno) -> string {
    let i = sort::search(error_list.length(), function(i: integer) -> boolean {
        return error_list[i].num >= e
    })
    if i < error_list.length() and error_list[i].num == e {
        return error_list[i].name
    }
    return ""
}

//go:linkname signal_name golang.org/x/sys/unix.SignalName
// signal_name returns the signal name for signal number s.
export function signal_name(s: syscall::Signal) -> string {
    let i = sort::search(signal_list.length(), function(i: integer) -> boolean {
        return signal_list[i].num >= s
    })
    if i < signal_list.length() and signal_list[i].num == s {
        return signal_list[i].name
    }
    return ""
}

//go:linkname signal_num golang.org/x/sys/unix.SignalNum
// signal_num returns the syscall.Signal for signal named s,
// or 0 if a signal with such name is not found.
// The signal name should start with "SIG".
export function signal_num(s: string) -> syscall::Signal {
    signal_name_map_once.do(function() {
        signal_name_map = ({string: syscall::Signal})::with_capacity(signal_list.length())
        for signal in signal_list {
            signal_name_map[signal.name] = signal.num
        }
    })
    return signal_name_map[s]
}

// clen returns the index of the first NULL byte in n or n.length() if n contains no NULL byte.
function clen(n: [byte]) -> integer {
    let mutable i = bytes::index_byte(n, 0)
    if i == -1 {
        i = n.length()
    }
    return i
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

//go:linkname mmap golang.org/x/sys/unix.Mmap
export function mmap(fd: integer, offset: int64, length: integer, prot: integer, flags: integer) -> ([byte], Error) {
    return mapper.mmap(fd, offset, length, prot, flags)
}

//go:linkname munmap golang.org/x/sys/unix.Munmap
export function munmap(b: [byte]) -> Error {
    return mapper.munmap(b)
}

//go:linkname mmap_ptr golang.org/x/sys/unix.MmapPtr
export function mmap_ptr(fd: integer, offset: int64, addr: unsafe::Pointer, length: uintptr, prot: integer, flags: integer) -> (unsafe::Pointer, Error) {
    let mutable err: Error = nil
    let mutable xaddr: uintptr = 0
    (xaddr, err) = mapper.mmap_field(addr as uintptr, length, prot, flags, fd, offset)
    return (xaddr as unsafe::Pointer, err)
}

//go:linkname munmap_ptr golang.org/x/sys/unix.MunmapPtr
export function munmap_ptr(addr: unsafe::Pointer, length: uintptr) -> Error {
    return mapper.munmap_field(addr as uintptr, length)
}

//go:linkname read golang.org/x/sys/unix.Read
export function read(fd: integer, mutable p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    (n, err) = read_inner(fd, p)
    if RACEENABLED {
        if n > 0 {
            race_write_range((&p[0]) as unsafe::Pointer, n)
        }
        if err == nil {
            race_acquire((&io_sync) as unsafe::Pointer)
        }
    }
    return (n, err)
}

//go:linkname write golang.org/x/sys/unix.Write
export function write(fd: integer, mutable p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    if RACEENABLED {
        race_release_merge((&io_sync) as unsafe::Pointer)
    }
    (n, err) = write_inner(fd, p)
    if RACEENABLED and n > 0 {
        race_read_range((&p[0]) as unsafe::Pointer, n)
    }
    return (n, err)
}

//go:linkname pread golang.org/x/sys/unix.Pread
export function pread(fd: integer, mutable p: [byte], offset: int64) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    (n, err) = pread_inner(fd, p, offset)
    if RACEENABLED {
        if n > 0 {
            race_write_range((&p[0]) as unsafe::Pointer, n)
        }
        if err == nil {
            race_acquire((&io_sync) as unsafe::Pointer)
        }
    }
    return (n, err)
}

//go:linkname pwrite golang.org/x/sys/unix.Pwrite
export function pwrite(fd: integer, mutable p: [byte], offset: int64) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    if RACEENABLED {
        race_release_merge((&io_sync) as unsafe::Pointer)
    }
    (n, err) = pwrite_inner(fd, p, offset)
    if RACEENABLED and n > 0 {
        race_read_range((&p[0]) as unsafe::Pointer, n)
    }
    return (n, err)
}

//go:linkname socket_disable_i_pv6 golang.org/x/sys/unix.SocketDisableIPv6
// For testing: clients can set this flag to force
// creation of IPv6 sockets to return EAFNOSUPPORT.
export let mutable socket_disable_i_pv6: boolean

// Sockaddr represents a socket address.
export interface Sockaddr {
    private function sockaddr() -> (unsafe::Pointer, Socklen, Error)
}

// SockaddrInet4 implements the Sockaddr interface for AF_INET type sockets.
export struct SockaddrInet4 {
    export port: integer,
    export addr: [byte; 4],
    raw: RawSockaddrInet4,
}

// SockaddrInet6 implements the Sockaddr interface for AF_INET6 type sockets.
export struct SockaddrInet6 {
    export port: integer,
    export zone_id: uint32,
    export addr: [byte; 16],
    raw: RawSockaddrInet6,
}

// SockaddrUnix implements the Sockaddr interface for AF_UNIX type sockets.
export struct SockaddrUnix {
    export name: string,
    raw: RawSockaddrUnix,
}

//go:linkname bind golang.org/x/sys/unix.Bind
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

//go:linkname connect golang.org/x/sys/unix.Connect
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

//go:linkname getpeername golang.org/x/sys/unix.Getpeername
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
    return any_to_sockaddr(fd, &rsa)
}

//go:linkname getsockopt_byte golang.org/x/sys/unix.GetsockoptByte
export function getsockopt_byte(fd: integer, level: integer, opt: integer) -> (byte, Error) {
    let mutable err: Error = nil
    let mutable n: byte = 0
    let mutable vallen = 1 as Socklen
    err = getsockopt(fd, level, opt, (&n) as unsafe::Pointer, &vallen)
    return (n, err)
}

//go:linkname getsockopt_int golang.org/x/sys/unix.GetsockoptInt
export function getsockopt_int(fd: integer, level: integer, opt: integer) -> (integer, Error) {
    let mutable err: Error = nil
    let mutable n: int32 = 0
    let mutable vallen = 4 as Socklen
    err = getsockopt(fd, level, opt, (&n) as unsafe::Pointer, &vallen)
    return (n as integer, err)
}

//go:linkname getsockopt_inet4_addr golang.org/x/sys/unix.GetsockoptInet4Addr
export function getsockopt_inet4_addr(fd: integer, level: integer, opt: integer) -> ([byte; 4], Error) {
    let mutable value: [byte; 4] = ([byte; 4])::zero()
    let mutable err: Error = nil
    let mutable vallen = 4 as Socklen
    err = getsockopt(fd, level, opt, (&value[0]) as unsafe::Pointer, &vallen)
    return (value, err)
}

//go:linkname getsockopt_ip_mreq golang.org/x/sys/unix.GetsockoptIPMreq
export function getsockopt_ip_mreq(fd: integer, level: integer, opt: integer) -> (&IPMreq, Error) {
    let mutable value = IPMreq {}
    let mutable vallen = SIZEOF_IP_MREQ as Socklen
    let err = getsockopt(fd, level, opt, (&value) as unsafe::Pointer, &vallen)
    return (&value, err)
}

//go:linkname getsockopt_i_pv6_mreq golang.org/x/sys/unix.GetsockoptIPv6Mreq
export function getsockopt_i_pv6_mreq(fd: integer, level: integer, opt: integer) -> (&IPv6Mreq, Error) {
    let mutable value = IPv6Mreq {}
    let mutable vallen = SIZEOF_I_PV6_MREQ as Socklen
    let err = getsockopt(fd, level, opt, (&value) as unsafe::Pointer, &vallen)
    return (&value, err)
}

//go:linkname getsockopt_i_pv6_mtu_info golang.org/x/sys/unix.GetsockoptIPv6MTUInfo
export function getsockopt_i_pv6_mtu_info(fd: integer, level: integer, opt: integer) -> (&IPv6MTUInfo, Error) {
    let mutable value = IPv6MTUInfo {}
    let mutable vallen = SIZEOF_I_PV6_MTU_INFO as Socklen
    let err = getsockopt(fd, level, opt, (&value) as unsafe::Pointer, &vallen)
    return (&value, err)
}

//go:linkname getsockopt_icm_pv6_filter golang.org/x/sys/unix.GetsockoptICMPv6Filter
export function getsockopt_icm_pv6_filter(fd: integer, level: integer, opt: integer) -> (&ICMPv6Filter, Error) {
    let mutable value = ICMPv6Filter {}
    let mutable vallen = SIZEOF_ICM_PV6_FILTER as Socklen
    let err = getsockopt(fd, level, opt, (&value) as unsafe::Pointer, &vallen)
    return (&value, err)
}

//go:linkname getsockopt_linger golang.org/x/sys/unix.GetsockoptLinger
export function getsockopt_linger(fd: integer, level: integer, opt: integer) -> (&Linger, Error) {
    let mutable linger = Linger {}
    let mutable vallen = SIZEOF_LINGER as Socklen
    let err = getsockopt(fd, level, opt, (&linger) as unsafe::Pointer, &vallen)
    return (&linger, err)
}

//go:linkname getsockopt_timeval golang.org/x/sys/unix.GetsockoptTimeval
export function getsockopt_timeval(fd: integer, level: integer, opt: integer) -> (&Timeval, Error) {
    let mutable tv = Timeval {}
    let mutable vallen = unsafe::sizeof(tv) as Socklen
    let err = getsockopt(fd, level, opt, (&tv) as unsafe::Pointer, &vallen)
    return (&tv, err)
}

//go:linkname getsockopt_uint64 golang.org/x/sys/unix.GetsockoptUint64
export function getsockopt_uint64(fd: integer, level: integer, opt: integer) -> (uint64, Error) {
    let mutable err: Error = nil
    let mutable n: uint64 = 0
    let mutable vallen = 8 as Socklen
    err = getsockopt(fd, level, opt, (&n) as unsafe::Pointer, &vallen)
    return (n, err)
}

//go:linkname recvfrom golang.org/x/sys/unix.Recvfrom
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
        (from, err) = any_to_sockaddr(fd, &rsa)
    }
    return (n, from, err)
}

//go:linkname recvmsg golang.org/x/sys/unix.Recvmsg
// recvmsg receives a message from a socket using the recvmsg system call. The
// received non-control data will be written to p, and any "out of band"
// control data will be written to oob. The flags are passed to recvmsg.
// The results are:
// - n is the number of non-control data bytes read into p
// - oobn is the number of control data bytes read into oob; this may be interpreted using `parse_socket_control_message`
// - recvflags is flags returned by recvmsg
// - from is the address of the sender
// If the underlying socket type is not SOCK_DGRAM, a received message
// containing oob data and a single '\0' of non-control data is treated as if
// the message contained only control data, i.e. n will be zero on return.
export function recvmsg(fd: integer, mutable p: [byte], oob: [byte], flags: integer) -> (integer, integer, integer, Sockaddr, Error) {
    let mutable n: integer = 0
    let mutable oobn: integer = 0
    let mutable recvflags: integer = 0
    let mutable from: Sockaddr = nil
    let mutable err: Error = nil
    let mutable iov: [Iovec; 1] = ([Iovec; 1])::zero()
    if p.length() > 0 {
        iov[0].base = &p[0]
        iov[0].set_len(p.length())
    }
    let mutable rsa = RawSockaddrAny {}
    {
        (n, oobn, recvflags, err) = recvmsg_raw(fd, iov[..], oob, flags, &rsa)
        if err != nil {
            return (n, oobn, recvflags, from, err)
        }
    }
    if rsa.addr.family != AF_UNSPEC {
        (from, err) = any_to_sockaddr(fd, &rsa)
    }
    return (n, oobn, recvflags, from, err)
}

//go:linkname recvmsg_buffers golang.org/x/sys/unix.RecvmsgBuffers
// recvmsg_buffers receives a message from a socket using the recvmsg system
// call. This function is equivalent to Recvmsg, but non-control data read is
// scattered into the buffers slices.
export function recvmsg_buffers(fd: integer, mutable buffers: [[byte]], oob: [byte], flags: integer) -> (integer, integer, integer, Sockaddr, Error) {
    let mutable n: integer = 0
    let mutable oobn: integer = 0
    let mutable recvflags: integer = 0
    let mutable from: Sockaddr = nil
    let mutable err: Error = nil
    let mutable iov = ([Iovec])::with_length(buffers.length())
    for i in 0..<buffers.length() {
        if buffers[i].length() > 0 {
            iov[i].base = &buffers[i][0]
            iov[i].set_len(buffers[i].length())
        } else {
            iov[i].base = (&zero) as unsafe::Pointer as &byte
        }
    }
    let mutable rsa = RawSockaddrAny {}
    {
        (n, oobn, recvflags, err) = recvmsg_raw(fd, iov, oob, flags, &rsa)
        if err != nil {
            return (n, oobn, recvflags, from, err)
        }
    }
    if rsa.addr.family != AF_UNSPEC {
        (from, err) = any_to_sockaddr(fd, &rsa)
    }
    return (n, oobn, recvflags, from, err)
}

//go:linkname sendmsg golang.org/x/sys/unix.Sendmsg
// sendmsg sends a message on a socket to an address using the sendmsg system
// call. This function is equivalent to SendmsgN, but does not return the
// number of bytes actually sent.
export function sendmsg(fd: integer, p: [byte], oob: [byte], to: Sockaddr, flags: integer) -> Error {
    let mutable err: Error = nil
    (_, err) = sendmsg_n(fd, p, oob, to, flags)
    return err
}

//go:linkname sendmsg_n golang.org/x/sys/unix.SendmsgN
// sendmsg_n sends a message on a socket to an address using the sendmsg system
// call. p contains the non-control data to send, and oob contains the "out of
// band" control data. The flags are passed to sendmsg. The number of
// non-control bytes actually written to the socket is returned.
// Some socket types do not support sending control data without accompanying
// non-control data. If p is empty, and oob contains control data, and the
// underlying socket type is not SOCK_DGRAM, p will be treated as containing a
// single '\0' and the return value will indicate zero bytes sent.
// The Go function Recvmsg, if called with an empty p and a non-empty oob,
// will read and ignore this additional '\0'.  If the message is received by
// code that does not use Recvmsg, or that does not use Go at all, that code
// will need to be written to expect and ignore the additional '\0'.
// If you need to send non-empty oob with p actually empty, and if the
// underlying socket type supports it, you can do so via a raw system call as
// follows:
// msg := &unix.Msghdr{
// Control: &oob[0],
// }
// msg.SetControllen(oob.length())
// n, _, errno := unix.Syscall(unix.SYS_SENDMSG, uintptr(fd), uintptr(unsafe.Pointer(msg)), flags)
export function sendmsg_n(fd: integer, mutable p: [byte], oob: [byte], to: Sockaddr, flags: integer) -> (integer, Error) {
    let mutable err: Error = nil
    let mutable iov: [Iovec; 1] = ([Iovec; 1])::zero()
    if p.length() > 0 {
        iov[0].base = &p[0]
        iov[0].set_len(p.length())
    }
    let mutable ptr: unsafe::Pointer = nil
    let mutable salen: Socklen = 0
    if to != nil {
        (ptr, salen, err) = to.sockaddr()
        if err != nil {
            return (0, err)
        }
    }
    return sendmsg_n_inner(fd, iov[..], oob, ptr, salen, flags)
}

//go:linkname sendmsg_buffers golang.org/x/sys/unix.SendmsgBuffers
// sendmsg_buffers sends a message on a socket to an address using the sendmsg
// system call. This function is equivalent to SendmsgN, but the non-control
// data is gathered from buffers.
export function sendmsg_buffers(fd: integer, mutable buffers: [[byte]], oob: [byte], to: Sockaddr, flags: integer) -> (integer, Error) {
    let mutable err: Error = nil
    let mutable iov = ([Iovec])::with_length(buffers.length())
    for i in 0..<buffers.length() {
        if buffers[i].length() > 0 {
            iov[i].base = &buffers[i][0]
            iov[i].set_len(buffers[i].length())
        } else {
            iov[i].base = (&zero) as unsafe::Pointer as &byte
        }
    }
    let mutable ptr: unsafe::Pointer = nil
    let mutable salen: Socklen = 0
    if to != nil {
        (ptr, salen, err) = to.sockaddr()
        if err != nil {
            return (0, err)
        }
    }
    return sendmsg_n_inner(fd, iov, oob, ptr, salen, flags)
}

//go:linkname send golang.org/x/sys/unix.Send
export function send(s: integer, buf: [byte], flags: integer) -> Error {
    return sendto_inner(s, buf, flags, nil, 0)
}

//go:linkname sendto golang.org/x/sys/unix.Sendto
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

//go:linkname setsockopt_byte golang.org/x/sys/unix.SetsockoptByte
export function setsockopt_byte(fd: integer, level: integer, opt: integer, mutable value: byte) -> Error {
    return setsockopt(fd, level, opt, (&value) as unsafe::Pointer, 1)
}

//go:linkname setsockopt_int golang.org/x/sys/unix.SetsockoptInt
export function setsockopt_int(fd: integer, level: integer, opt: integer, value: integer) -> Error {
    let mutable n = value as int32
    return setsockopt(fd, level, opt, (&n) as unsafe::Pointer, 4)
}

//go:linkname setsockopt_inet4_addr golang.org/x/sys/unix.SetsockoptInet4Addr
export function setsockopt_inet4_addr(fd: integer, level: integer, opt: integer, mutable value: [byte; 4]) -> Error {
    return setsockopt(fd, level, opt, (&value[0]) as unsafe::Pointer, 4)
}

//go:linkname setsockopt_ip_mreq golang.org/x/sys/unix.SetsockoptIPMreq
export function setsockopt_ip_mreq(fd: integer, level: integer, opt: integer, mreq: &IPMreq) -> Error {
    return setsockopt(fd, level, opt, mreq as unsafe::Pointer, SIZEOF_IP_MREQ)
}

//go:linkname setsockopt_i_pv6_mreq golang.org/x/sys/unix.SetsockoptIPv6Mreq
export function setsockopt_i_pv6_mreq(fd: integer, level: integer, opt: integer, mreq: &IPv6Mreq) -> Error {
    return setsockopt(fd, level, opt, mreq as unsafe::Pointer, SIZEOF_I_PV6_MREQ)
}

//go:linkname setsockopt_icm_pv6_filter golang.org/x/sys/unix.SetsockoptICMPv6Filter
export function setsockopt_icm_pv6_filter(fd: integer, level: integer, opt: integer, filter: &ICMPv6Filter) -> Error {
    return setsockopt(fd, level, opt, filter as unsafe::Pointer, SIZEOF_ICM_PV6_FILTER)
}

//go:linkname setsockopt_linger golang.org/x/sys/unix.SetsockoptLinger
export function setsockopt_linger(fd: integer, level: integer, opt: integer, l: &Linger) -> Error {
    return setsockopt(fd, level, opt, l as unsafe::Pointer, SIZEOF_LINGER)
}

//go:linkname setsockopt_string golang.org/x/sys/unix.SetsockoptString
export function setsockopt_string(fd: integer, level: integer, opt: integer, s: string) -> Error {
    let mutable p: unsafe::Pointer = nil
    if s.length() > 0 {
        p = (&(s as [byte])[0]) as unsafe::Pointer
    }
    return setsockopt(fd, level, opt, p, s.length() as uintptr)
}

//go:linkname setsockopt_timeval golang.org/x/sys/unix.SetsockoptTimeval
export function setsockopt_timeval(fd: integer, level: integer, opt: integer, tv: &Timeval) -> Error {
    return setsockopt(fd, level, opt, tv as unsafe::Pointer, unsafe::sizeof(*tv))
}

//go:linkname setsockopt_uint64 golang.org/x/sys/unix.SetsockoptUint64
export function setsockopt_uint64(fd: integer, level: integer, opt: integer, mutable value: uint64) -> Error {
    return setsockopt(fd, level, opt, (&value) as unsafe::Pointer, 8)
}

//go:linkname socket golang.org/x/sys/unix.Socket
export function socket(domain: integer, typ: integer, proto: integer) -> (integer, Error) {
    let mutable fd: integer = 0
    let mutable err: Error = nil
    if domain == AF_INET6 and socket_disable_i_pv6 {
        return (-1, EAFNOSUPPORT)
    }
    (fd, err) = socket_inner(domain, typ, proto)
    return (fd, err)
}

//go:linkname socketpair golang.org/x/sys/unix.Socketpair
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

//go:linkname io_sync golang.org/x/sys/unix.ioSync
let mutable io_sync: int64

//go:linkname close_on_exec golang.org/x/sys/unix.CloseOnExec
export function close_on_exec(fd: integer) {
    fcntl(fd, F_SETFD, FD_CLOEXEC)
}

//go:linkname set_nonblock golang.org/x/sys/unix.SetNonblock
export function set_nonblock(fd: integer, nonblocking: boolean) -> Error {
    let mutable err: Error = nil
    let mutable flag: integer = 0
    (flag, err) = fcntl(fd, F_GETFL, 0)
    if err != nil {
        return err
    }
    if (flag & O_NONBLOCK != 0) == nonblocking {
        return nil
    }
    if nonblocking {
        flag |= O_NONBLOCK
    } else {
        flag &= ~O_NONBLOCK
    }
    (_, err) = fcntl(fd, F_SETFL, flag)
    return err
}

//go:linkname exec golang.org/x/sys/unix.Exec
// exec calls execve(2), which replaces the calling executable in the process
// tree. argv0 should be the full path to an executable ("/bin/ls") and the
// executable name should also be the first argument in argv (["ls", "-l"]).
// envv are the environment variables that should be passed to the new
// process (["USER=go", "PWD=/tmp"]).
export function exec(argv0: string, argv: [string], envv: [string]) -> Error {
    return syscall::exec(argv0, argv, envv)
}

//go:linkname lutimes golang.org/x/sys/unix.Lutimes
// lutimes sets the access and modification times tv on path. If path refers to
// a symlink, it is not dereferenced and the timestamps are set on the symlink.
// If tv is nil, the access and modification times are set to the current time.
// Otherwise tv must contain exactly 2 elements, with access time as the first
// element and modification time as the second element.
export function lutimes(path: string, tv: [Timeval]) -> Error {
    if tv == nil {
        return utimes_nano_at(AT_FDCWD, path, nil, AT_SYMLINK_NOFOLLOW)
    }
    if tv.length() != 2 {
        return EINVAL
    }
    let ts: [Timespec] = [nsec_to_timespec(timeval_to_nsec(tv[0])), nsec_to_timespec(timeval_to_nsec(tv[1]))]
    return utimes_nano_at(AT_FDCWD, path, ts, AT_SYMLINK_NOFOLLOW)
}

//go:linkname empty_iovecs golang.org/x/sys/unix.emptyIovecs
// empty_iovecs reports whether there are no bytes in the slice of Iovec.
function empty_iovecs(iov: [Iovec]) -> boolean {
    for i in 0..<iov.length() {
        if iov[i].len > 0 {
            return false
        }
    }
    return true
}

//go:linkname setrlimit golang.org/x/sys/unix.Setrlimit
// setrlimit sets a resource limit.
export function setrlimit(resource: integer, rlim: &Rlimit) -> Error {
    return syscall::setrlimit(resource, rlim as &syscall::Rlimit)
}
