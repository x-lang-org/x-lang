// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build unix || (js && wasm) || wasip1

// X 0.0.1 — src/internal/poll/fd_unix.x
module poll

import internal.strconv
import internal.syscall.unix
import io
import sync.atomic
import syscall
import unsafe as _

// FD is a file descriptor. The net and os packages use this type as a
// field of a larger type representing a network connection or OS file.
export struct FD {
    fdmu: FdMutex,
    export sysfd: integer,
    export sys_file: SysFile,
    pd: PollDesc,
    csema: uint32,
    is_blocking: uint32,
    export is_stream: boolean,
    export zero_read_is_eof: boolean,
    is_file: boolean,
}

// FD.init initializes the FD. The Sysfd field should already be set.
// This can be called multiple times on a single FD.
// The net argument is a network name from the net package (e.g., "tcp"),
// or "file".
// Set pollable to true if fd should be managed by runtime netpoll.
export function (mutable fd: &FD).init(net: string, pollable: boolean) -> Error {
    fd.sys_file.init()
    if net == "file" {
        fd.is_file = true
    }
    if not pollable {
        fd.is_blocking = 1
        return nil
    }
    let err = fd.pd.init(fd)
    if err != nil {
        fd.is_blocking = 1
    }
    return err
}

// Destroy closes the file descriptor. This is called when there are
// no remaining references.
function (mutable fd: &FD).destroy() -> Error {
    fd.pd.close()
    let err = fd.sys_file.destroy(fd.sysfd)
    fd.sysfd = -1
    runtime_semrelease(&fd.csema)
    return err
}

// FD.close closes the FD. The underlying file descriptor is closed by the
// destroy method when there are no remaining references.
export function (mutable fd: &FD).close() -> Error {
    if not fd.fdmu.incref_and_close() {
        return err_closing(fd.is_file)
    }
    fd.pd.evict()
    let err = fd.decref()
    if fd.is_blocking == 0 {
        runtime_semacquire(&fd.csema)
    }
    return err
}

// FD.set_blocking puts the file into blocking mode.
export function (mutable fd: &FD).set_blocking() -> Error {
    {
        let err = fd.incref()
        if err != nil {
            return err
        }
    }
    defer fd.decref()
    atomic::store_uint32(&fd.is_blocking, 1)
    return syscall::set_nonblock(fd.sysfd, false)
}

// Darwin and FreeBSD can't read or write 2GB+ files at a time,
// even on 64-bit systems.
// The same is true of socket implementations on many systems.
// See golang.org/issue/7812 and golang.org/issue/16266.
// Use 1GB instead of, say, 2GB-1, to keep subsequent reads aligned.
const MAX_RW = 1 << 30

// FD.read implements io.Reader.
export function (mutable fd: &FD).read(mutable p: [byte]) -> (integer, Error) {
    {
        let err = fd.read_lock()
        if err != nil {
            return (0, err)
        }
    }
    defer fd.read_unlock()
    if p.length() == 0 {
        return (0, nil)
    }
    {
        let err = fd.pd.prepare_read(fd.is_file)
        if err != nil {
            return (0, err)
        }
    }
    if fd.is_stream and p.length() > MAX_RW {
        p = p[..<MAX_RW]
    }
    loop {
        let (mutable n, mutable err) = ignoring_eintrio(syscall::read, fd.sysfd, p)
        if err != nil {
            n = 0
            if err == syscall::EAGAIN and fd.pd.pollable() {
                {
                    err = fd.pd.wait_read(fd.is_file)
                    if err == nil {
                        continue
                    }
                }
            }
        }
        err = fd.eof_error_inner(n, err)
        return (n, err)
    }
}

// FD.pread wraps the pread system call.
export function (mutable fd: &FD).pread(mutable p: [byte], off: int64) -> (integer, Error) {
    {
        let err = fd.incref()
        if err != nil {
            return (0, err)
        }
    }
    if fd.is_stream and p.length() > MAX_RW {
        p = p[..<MAX_RW]
    }
    let (mutable n, mutable err) = ignoring_eintr2(function() -> (integer, Error) {
        return syscall::pread(fd.sysfd, p, off)
    })
    if err != nil {
        n = 0
    }
    fd.decref()
    err = fd.eof_error_inner(n, err)
    return (n, err)
}

// FD.read_from wraps the recvfrom network call.
export function (mutable fd: &FD).read_from(p: [byte]) -> (integer, syscall::Sockaddr, Error) {
    {
        let err = fd.read_lock()
        if err != nil {
            return (0, nil, err)
        }
    }
    defer fd.read_unlock()
    {
        let err = fd.pd.prepare_read(fd.is_file)
        if err != nil {
            return (0, nil, err)
        }
    }
    loop {
        let (mutable n, sa, mutable err) = syscall::recvfrom(fd.sysfd, p, 0)
        if err != nil {
            if err == syscall::EINTR {
                continue
            }
            n = 0
            if err == syscall::EAGAIN and fd.pd.pollable() {
                {
                    err = fd.pd.wait_read(fd.is_file)
                    if err == nil {
                        continue
                    }
                }
            }
        }
        err = fd.eof_error_inner(n, err)
        return (n, sa, err)
    }
}

// FD.read_from_inet4 wraps the recvfrom network call for IPv4.
export function (mutable fd: &FD).read_from_inet4(p: [byte], from: &syscall::SockaddrInet4) -> (integer, Error) {
    {
        let err = fd.read_lock()
        if err != nil {
            return (0, err)
        }
    }
    defer fd.read_unlock()
    {
        let err = fd.pd.prepare_read(fd.is_file)
        if err != nil {
            return (0, err)
        }
    }
    loop {
        let (mutable n, mutable err) = unix::recvfrom_inet4(fd.sysfd, p, 0, from)
        if err != nil {
            if err == syscall::EINTR {
                continue
            }
            n = 0
            if err == syscall::EAGAIN and fd.pd.pollable() {
                {
                    err = fd.pd.wait_read(fd.is_file)
                    if err == nil {
                        continue
                    }
                }
            }
        }
        err = fd.eof_error_inner(n, err)
        return (n, err)
    }
}

// FD.read_from_inet6 wraps the recvfrom network call for IPv6.
export function (mutable fd: &FD).read_from_inet6(p: [byte], from: &syscall::SockaddrInet6) -> (integer, Error) {
    {
        let err = fd.read_lock()
        if err != nil {
            return (0, err)
        }
    }
    defer fd.read_unlock()
    {
        let err = fd.pd.prepare_read(fd.is_file)
        if err != nil {
            return (0, err)
        }
    }
    loop {
        let (mutable n, mutable err) = unix::recvfrom_inet6(fd.sysfd, p, 0, from)
        if err != nil {
            if err == syscall::EINTR {
                continue
            }
            n = 0
            if err == syscall::EAGAIN and fd.pd.pollable() {
                {
                    err = fd.pd.wait_read(fd.is_file)
                    if err == nil {
                        continue
                    }
                }
            }
        }
        err = fd.eof_error_inner(n, err)
        return (n, err)
    }
}

// FD.read_msg wraps the recvmsg network call.
export function (mutable fd: &FD).read_msg(p: [byte], oob: [byte], flags: integer) -> (integer, integer, integer, syscall::Sockaddr, Error) {
    {
        let err = fd.read_lock()
        if err != nil {
            return (0, 0, 0, nil, err)
        }
    }
    defer fd.read_unlock()
    {
        let err = fd.pd.prepare_read(fd.is_file)
        if err != nil {
            return (0, 0, 0, nil, err)
        }
    }
    loop {
        let (n, oobn, sysflags, sa, mutable err) = syscall::recvmsg(fd.sysfd, p, oob, flags)
        if err != nil {
            if err == syscall::EINTR {
                continue
            }
            if err == syscall::EAGAIN and fd.pd.pollable() {
                {
                    err = fd.pd.wait_read(fd.is_file)
                    if err == nil {
                        continue
                    }
                }
            }
        }
        err = fd.eof_error_inner(n, err)
        return (n, oobn, sysflags, sa, err)
    }
}

// FD.read_msg_inet4 is ReadMsg, but specialized for syscall.SockaddrInet4.
export function (mutable fd: &FD).read_msg_inet4(p: [byte], oob: [byte], flags: integer, sa4: &syscall::SockaddrInet4) -> (integer, integer, integer, Error) {
    {
        let err = fd.read_lock()
        if err != nil {
            return (0, 0, 0, err)
        }
    }
    defer fd.read_unlock()
    {
        let err = fd.pd.prepare_read(fd.is_file)
        if err != nil {
            return (0, 0, 0, err)
        }
    }
    loop {
        let (n, oobn, sysflags, mutable err) = unix::recvmsg_inet4(fd.sysfd, p, oob, flags, sa4)
        if err != nil {
            if err == syscall::EINTR {
                continue
            }
            if err == syscall::EAGAIN and fd.pd.pollable() {
                {
                    err = fd.pd.wait_read(fd.is_file)
                    if err == nil {
                        continue
                    }
                }
            }
        }
        err = fd.eof_error_inner(n, err)
        return (n, oobn, sysflags, err)
    }
}

// FD.read_msg_inet6 is ReadMsg, but specialized for syscall.SockaddrInet6.
export function (mutable fd: &FD).read_msg_inet6(p: [byte], oob: [byte], flags: integer, sa6: &syscall::SockaddrInet6) -> (integer, integer, integer, Error) {
    {
        let err = fd.read_lock()
        if err != nil {
            return (0, 0, 0, err)
        }
    }
    defer fd.read_unlock()
    {
        let err = fd.pd.prepare_read(fd.is_file)
        if err != nil {
            return (0, 0, 0, err)
        }
    }
    loop {
        let (n, oobn, sysflags, mutable err) = unix::recvmsg_inet6(fd.sysfd, p, oob, flags, sa6)
        if err != nil {
            if err == syscall::EINTR {
                continue
            }
            if err == syscall::EAGAIN and fd.pd.pollable() {
                {
                    err = fd.pd.wait_read(fd.is_file)
                    if err == nil {
                        continue
                    }
                }
            }
        }
        err = fd.eof_error_inner(n, err)
        return (n, oobn, sysflags, err)
    }
}

// FD.write implements io.Writer.
export function (mutable fd: &FD).write(p: [byte]) -> (integer, Error) {
    {
        let err = fd.write_lock()
        if err != nil {
            return (0, err)
        }
    }
    defer fd.write_unlock()
    {
        let err = fd.pd.prepare_write(fd.is_file)
        if err != nil {
            return (0, err)
        }
    }
    let mutable nn: integer = 0
    loop {
        let mutable max = p.length()
        if fd.is_stream and max - nn > MAX_RW {
            max = nn + MAX_RW
        }
        let (n, mutable err) = ignoring_eintrio(syscall::write, fd.sysfd, p[nn..<max])
        if n > 0 {
            if n > max - nn {
                panic("invalid return from write: got " + strconv::itoa(n) + " from a write of " + strconv::itoa(max - nn))
            }
            nn += n
        }
        if nn == p.length() {
            return (nn, err)
        }
        if err == syscall::EAGAIN and fd.pd.pollable() {
            {
                err = fd.pd.wait_write(fd.is_file)
                if err == nil {
                    continue
                }
            }
        }
        if err != nil {
            return (nn, err)
        }
        if n == 0 {
            return (nn, io::err_unexpected_eof)
        }
    }
}

// FD.pwrite wraps the pwrite system call.
export function (mutable fd: &FD).pwrite(p: [byte], off: int64) -> (integer, Error) {
    {
        let err = fd.incref()
        if err != nil {
            return (0, err)
        }
    }
    defer fd.decref()
    let mutable nn: integer = 0
    loop {
        let mutable max = p.length()
        if fd.is_stream and max - nn > MAX_RW {
            max = nn + MAX_RW
        }
        let (n, err) = syscall::pwrite(fd.sysfd, p[nn..<max], off + (nn as int64))
        if err == syscall::EINTR {
            continue
        }
        if n > 0 {
            nn += n
        }
        if nn == p.length() {
            return (nn, err)
        }
        if err != nil {
            return (nn, err)
        }
        if n == 0 {
            return (nn, io::err_unexpected_eof)
        }
    }
}

// FD.write_to_inet4 wraps the sendto network call for IPv4 addresses.
export function (mutable fd: &FD).write_to_inet4(p: [byte], sa: &syscall::SockaddrInet4) -> (integer, Error) {
    {
        let err = fd.write_lock()
        if err != nil {
            return (0, err)
        }
    }
    defer fd.write_unlock()
    {
        let err = fd.pd.prepare_write(fd.is_file)
        if err != nil {
            return (0, err)
        }
    }
    loop {
        let mutable err = unix::sendto_inet4(fd.sysfd, p, 0, sa)
        if err == syscall::EINTR {
            continue
        }
        if err == syscall::EAGAIN and fd.pd.pollable() {
            {
                err = fd.pd.wait_write(fd.is_file)
                if err == nil {
                    continue
                }
            }
        }
        if err != nil {
            return (0, err)
        }
        return (p.length(), nil)
    }
}

// FD.write_to_inet6 wraps the sendto network call for IPv6 addresses.
export function (mutable fd: &FD).write_to_inet6(p: [byte], sa: &syscall::SockaddrInet6) -> (integer, Error) {
    {
        let err = fd.write_lock()
        if err != nil {
            return (0, err)
        }
    }
    defer fd.write_unlock()
    {
        let err = fd.pd.prepare_write(fd.is_file)
        if err != nil {
            return (0, err)
        }
    }
    loop {
        let mutable err = unix::sendto_inet6(fd.sysfd, p, 0, sa)
        if err == syscall::EINTR {
            continue
        }
        if err == syscall::EAGAIN and fd.pd.pollable() {
            {
                err = fd.pd.wait_write(fd.is_file)
                if err == nil {
                    continue
                }
            }
        }
        if err != nil {
            return (0, err)
        }
        return (p.length(), nil)
    }
}

// FD.write_to wraps the sendto network call.
export function (mutable fd: &FD).write_to(p: [byte], sa: syscall::Sockaddr) -> (integer, Error) {
    {
        let err = fd.write_lock()
        if err != nil {
            return (0, err)
        }
    }
    defer fd.write_unlock()
    {
        let err = fd.pd.prepare_write(fd.is_file)
        if err != nil {
            return (0, err)
        }
    }
    loop {
        let mutable err = syscall::sendto(fd.sysfd, p, 0, sa)
        if err == syscall::EINTR {
            continue
        }
        if err == syscall::EAGAIN and fd.pd.pollable() {
            {
                err = fd.pd.wait_write(fd.is_file)
                if err == nil {
                    continue
                }
            }
        }
        if err != nil {
            return (0, err)
        }
        return (p.length(), nil)
    }
}

// FD.write_msg wraps the sendmsg network call.
export function (mutable fd: &FD).write_msg(p: [byte], oob: [byte], sa: syscall::Sockaddr) -> (integer, integer, Error) {
    {
        let err = fd.write_lock()
        if err != nil {
            return (0, 0, err)
        }
    }
    defer fd.write_unlock()
    {
        let err = fd.pd.prepare_write(fd.is_file)
        if err != nil {
            return (0, 0, err)
        }
    }
    loop {
        let (n, mutable err) = syscall::sendmsg_n(fd.sysfd, p, oob, sa, 0)
        if err == syscall::EINTR {
            continue
        }
        if err == syscall::EAGAIN and fd.pd.pollable() {
            {
                err = fd.pd.wait_write(fd.is_file)
                if err == nil {
                    continue
                }
            }
        }
        if err != nil {
            return (n, 0, err)
        }
        return (n, oob.length(), err)
    }
}

// FD.write_msg_inet4 is WriteMsg specialized for syscall.SockaddrInet4.
export function (mutable fd: &FD).write_msg_inet4(p: [byte], oob: [byte], sa: &syscall::SockaddrInet4) -> (integer, integer, Error) {
    {
        let err = fd.write_lock()
        if err != nil {
            return (0, 0, err)
        }
    }
    defer fd.write_unlock()
    {
        let err = fd.pd.prepare_write(fd.is_file)
        if err != nil {
            return (0, 0, err)
        }
    }
    loop {
        let (n, mutable err) = unix::sendmsg_n_inet4(fd.sysfd, p, oob, sa, 0)
        if err == syscall::EINTR {
            continue
        }
        if err == syscall::EAGAIN and fd.pd.pollable() {
            {
                err = fd.pd.wait_write(fd.is_file)
                if err == nil {
                    continue
                }
            }
        }
        if err != nil {
            return (n, 0, err)
        }
        return (n, oob.length(), err)
    }
}

// FD.write_msg_inet6 is WriteMsg specialized for syscall.SockaddrInet6.
export function (mutable fd: &FD).write_msg_inet6(p: [byte], oob: [byte], sa: &syscall::SockaddrInet6) -> (integer, integer, Error) {
    {
        let err = fd.write_lock()
        if err != nil {
            return (0, 0, err)
        }
    }
    defer fd.write_unlock()
    {
        let err = fd.pd.prepare_write(fd.is_file)
        if err != nil {
            return (0, 0, err)
        }
    }
    loop {
        let (n, mutable err) = unix::sendmsg_n_inet6(fd.sysfd, p, oob, sa, 0)
        if err == syscall::EINTR {
            continue
        }
        if err == syscall::EAGAIN and fd.pd.pollable() {
            {
                err = fd.pd.wait_write(fd.is_file)
                if err == nil {
                    continue
                }
            }
        }
        if err != nil {
            return (n, 0, err)
        }
        return (n, oob.length(), err)
    }
}

// FD.accept wraps the accept network call.
export function (mutable fd: &FD).accept() -> (integer, syscall::Sockaddr, string, Error) {
    {
        let err = fd.read_lock()
        if err != nil {
            return (-1, nil, "", err)
        }
    }
    defer fd.read_unlock()
    {
        let err = fd.pd.prepare_read(fd.is_file)
        if err != nil {
            return (-1, nil, "", err)
        }
    }
    loop {
        let (s, rsa, errcall, mutable err) = accept(fd.sysfd)
        if err == nil {
            return (s, rsa, "", err)
        }
        when err is {
            syscall::EINTR => {
                continue
            }
            syscall::EAGAIN => {
                if fd.pd.pollable() {
                    {
                        err = fd.pd.wait_read(fd.is_file)
                        if err == nil {
                            continue
                        }
                    }
                }
            }
            syscall::ECONNABORTED => {
                continue
            }
        }
        return (-1, nil, errcall, err)
    }
}

// FD.fchmod wraps syscall.Fchmod.
export function (mutable fd: &FD).fchmod(mode: uint32) -> Error {
    {
        let err = fd.incref()
        if err != nil {
            return err
        }
    }
    defer fd.decref()
    return ignoring_eintr(function() -> Error {
        return syscall::fchmod(fd.sysfd, mode)
    })
}

// FD.fstat wraps syscall.Fstat
export function (mutable fd: &FD).fstat(s: &syscall::Stat_t) -> Error {
    {
        let err = fd.incref()
        if err != nil {
            return err
        }
    }
    defer fd.decref()
    return ignoring_eintr(function() -> Error {
        return syscall::fstat(fd.sysfd, s)
    })
}

//x:linkname dup_cloexec_unsupported internal/poll.dupCloexecUnsupported
// dup_cloexec_unsupported indicates whether F_DUPFD_CLOEXEC is supported by the kernel.
let mutable dup_cloexec_unsupported: atomic::Bool

//x:linkname dup_close_on_exec internal/poll.DupCloseOnExec
// dup_close_on_exec dups fd and marks it close-on-exec.
export function dup_close_on_exec(fd: integer) -> (integer, string, Error) {
    if syscall::F_DUPFD_CLOEXEC != 0 and not dup_cloexec_unsupported.load() {
        let (r0, err) = unix::fcntl(fd, syscall::F_DUPFD_CLOEXEC, 0)
        if err == nil {
            return (r0, "", nil)
        }
        when err is {
            syscall::EINVAL | syscall::ENOSYS => {
                dup_cloexec_unsupported.store(true)
            }
            _ => {
                return (-1, "fcntl", err)
            }
        }
    }
    return dup_close_on_exec_old(fd)
}

// FD.dup duplicates the file descriptor.
export function (mutable fd: &FD).dup() -> (integer, string, Error) {
    {
        let err = fd.incref()
        if err != nil {
            return (-1, "", err)
        }
    }
    defer fd.decref()
    return dup_close_on_exec(fd.sysfd)
}

// FD.wait_write waits until data can be written to fd.
export function (mutable fd: &FD).wait_write() -> Error {
    return fd.pd.wait_write(fd.is_file)
}

// FD.write_once is for testing only. It makes a single write call.
export function (mutable fd: &FD).write_once(p: [byte]) -> (integer, Error) {
    {
        let err = fd.write_lock()
        if err != nil {
            return (0, err)
        }
    }
    defer fd.write_unlock()
    return ignoring_eintrio(syscall::write, fd.sysfd, p)
}

// FD.raw_read invokes the user-defined function f for a read operation.
export function (mutable fd: &FD).raw_read(f: (uintptr) -> boolean) -> Error {
    {
        let err = fd.read_lock()
        if err != nil {
            return err
        }
    }
    defer fd.read_unlock()
    {
        let err = fd.pd.prepare_read(fd.is_file)
        if err != nil {
            return err
        }
    }
    loop {
        if f(fd.sysfd as uintptr) {
            return nil
        }
        {
            let err = fd.pd.wait_read(fd.is_file)
            if err != nil {
                return err
            }
        }
    }
}

// FD.raw_write invokes the user-defined function f for a write operation.
export function (mutable fd: &FD).raw_write(f: (uintptr) -> boolean) -> Error {
    {
        let err = fd.write_lock()
        if err != nil {
            return err
        }
    }
    defer fd.write_unlock()
    {
        let err = fd.pd.prepare_write(fd.is_file)
        if err != nil {
            return err
        }
    }
    loop {
        if f(fd.sysfd as uintptr) {
            return nil
        }
        {
            let err = fd.pd.wait_write(fd.is_file)
            if err != nil {
                return err
            }
        }
    }
}

//x:linkname ignoring_eintrio internal/poll.ignoringEINTRIO
// ignoring_eintrio is like ignoringEINTR, but just for IO calls.
function ignoring_eintrio(fn: (integer, [byte]) -> (integer, Error), fd: integer, p: [byte]) -> (integer, Error) {
    loop {
        let (n, err) = fn(fd, p)
        if err != syscall::EINTR {
            return (n, err)
        }
    }
}
