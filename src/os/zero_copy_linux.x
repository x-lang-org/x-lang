// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/zero_copy_linux.go
module os

import internal.poll
import io
import syscall
import unsafe as _

//go:linkname poll_copy_file_range os.pollCopyFileRange
let poll_copy_file_range = poll::copy_file_range

//go:linkname poll_splice os.pollSplice
let poll_splice = poll::splice

function (mutable f: &File).write_to_inner(w: io::Writer) -> (int64, boolean, Error) {
    let mutable written: int64 = 0
    let mutable handled: boolean = false
    let mutable err: Error = nil
    let (pfd, network) = get_poll_fd_and_network(w)
    if pfd == nil or not pfd.is_stream or not is_unix_or_tcp(network as string) {
        return (written, handled, err)
    }
    let mutable sc: syscall::RawConn = nil
    (sc, err) = f.syscall_conn()
    if err != nil {
        return (written, handled, err)
    }
    let rerr = sc.read(function(fd: uintptr) -> boolean {
        (written, err, handled) = poll::send_file(pfd, fd, 0)
        return true
    })
    if err == nil {
        err = rerr
    }
    return (written, handled, wrap_syscall_error("sendfile", err))
}

function (mutable f: &File).read_from_inner(r: io::Reader) -> (int64, boolean, Error) {
    let mutable written: int64 = 0
    let mutable handled: boolean = false
    let mutable err: Error = nil
    if f.file.append_mode {
        return (0, false, nil)
    }
    (written, handled, err) = f.copy_file_range(r)
    if handled {
        return (written, handled, err)
    }
    return f.splice_to_file(r)
}

function (mutable f: &File).splice_to_file(mutable r: io::Reader) -> (int64, boolean, Error) {
    let mutable written: int64 = 0
    let mutable handled: boolean = false
    let mutable err: Error = nil
    let mutable remain: int64 = 0
    let mutable lr: &io::LimitedReader = nil
    {
        (lr, r, remain) = try_limited_reader(r)
        if remain <= 0 {
            return (0, true, nil)
        }
    }
    let (pfd, _) = get_poll_fd_and_network(r)
    if pfd == nil or not pfd.is_stream {
        return (written, handled, err)
    }
    (written, handled, err) = poll_splice(&f.file.pfd, pfd, remain)
    if lr != nil {
        lr.n = remain - written
    }
    return (written, handled, wrap_syscall_error("splice", err))
}

function (mutable f: &File).copy_file_range(mutable r: io::Reader) -> (int64, boolean, Error) {
    let mutable written: int64 = 0
    let mutable handled: boolean = false
    let mutable err: Error = nil
    let mutable remain: int64 = 0
    let mutable lr: &io::LimitedReader = nil
    {
        (lr, r, remain) = try_limited_reader(r)
        if remain <= 0 {
            return (0, true, nil)
        }
    }
    let mutable src: &File = nil
    when r is {
        &File as v => {
            src = v
        }
        FileWithoutWriteTo as v => {
            src = v.file
        }
        _ => {
            return (0, false, nil)
        }
    }
    if src.check_valid("ReadFrom") != nil {
        return (0, false, nil)
    }
    (written, handled, err) = poll_copy_file_range(&f.file.pfd, &src.file.pfd, remain)
    if lr != nil {
        lr.n -= written
    }
    return (written, handled, wrap_syscall_error("copy_file_range", err))
}

//go:linkname get_poll_fd_and_network os.getPollFDAndNetwork
// get_poll_fd_and_network tries to get the poll.FD and network type from the given interface
// by expecting the underlying type of i to be the implementation of syscall.Conn
// that contains a *net.rawConn.
function get_poll_fd_and_network(i: any) -> (&poll::FD, poll::StringValue) {
    let (sc, mutable ok) = try_as<syscall::Conn>(i)
    if not ok {
        return (nil, "")
    }
    let (rc, err) = sc.syscall_conn()
    if err != nil {
        return (nil, "")
    }
    let mutable irc: interface { function network() -> poll::StringValue; function poll_fd() -> &poll::FD } = nil
    (irc, ok) = try_as<interface { function poll_fd() -> &poll::FD; function network() -> poll::StringValue }>(rc)
    if not ok {
        return (nil, "")
    }
    return (irc.poll_fd(), irc.network())
}

//go:linkname is_unix_or_tcp os.isUnixOrTCP
function is_unix_or_tcp(network: string) -> boolean {
    when network is {
        "tcp" | "tcp4" | "tcp6" | "unix" => {
            return true
        }
        _ => {
            return false
        }
    }
}
