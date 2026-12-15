// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/net/fd_plan9.x
module net

import internal.poll
import io
import os
import syscall
import time

// Network file descriptor.
struct NetFD {
    pfd: poll::FD,
    net: string,
    n: string,
    dir: string,
    listen: &os::File,
    ctl: &os::File,
    data: &os::File,
    laddr: Addr,
    raddr: Addr,
    is_stream: boolean,
}

let netdir = "/net"

function new_fd(net: string, name: string, listen: &os::File, ctl: &os::File, data: &os::File, laddr: Addr, raddr: Addr) -> &NetFD {
    let mutable ret = &NetFD {
        net: net,
        n: name,
        dir: netdir + "/" + net + "/" + name,
        listen: listen,
        ctl: ctl,
        data: data,
        laddr: laddr,
        raddr: raddr,
    }
    ret.pfd.destroy = ret.destroy
    return ret
}

function (fd: &NetFD).init() -> Error {
    return nil
}

function (fd: &NetFD).name() -> string {
    let mutable ls: string = ""
    let mutable rs: string = ""
    if fd.laddr != nil {
        ls = fd.laddr.string()
    }
    if fd.raddr != nil {
        rs = fd.raddr.string()
    }
    return fd.net + ":" + ls + "->" + rs
}

function (fd: &NetFD).ok() -> boolean {
    return fd != nil and fd.ctl != nil
}

function (mutable fd: &NetFD).destroy() {
    if not fd.ok() {
        return
    }
    let mutable err = fd.ctl.close()
    if fd.data != nil {
        {
            let err1 = fd.data.close()
            if err1 != nil and err == nil {
                err = err1
            }
        }
    }
    if fd.listen != nil {
        {
            let err1 = fd.listen.close()
            if err1 != nil and err == nil {
                err = err1
            }
        }
    }
    fd.ctl = nil
    fd.data = nil
    fd.listen = nil
}

export function (mutable fd: &NetFD).read(b: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    if fd == nil {
        return (0, syscall::einval)
    }
    if fd.data == nil {
        return (0, err_closed)
    }
    (n, err) = fd.pfd.read(fd.data.read, b)
    if err == io::eof {
        if fd.data == nil {
            err = err_closed
        } else if fd.net == "udp" {
            n = 0
            err = nil
        }
    }
    return (n, err)
}

export function (mutable fd: &NetFD).write(b: [byte]) -> (integer, Error) {
    if not fd.ok() or fd.data == nil {
        return (0, syscall::einval)
    }
    return fd.pfd.write(fd.data.write, b)
}

function (mutable fd: &NetFD).close_read() -> Error {
    if not fd.ok() {
        return syscall::einval
    }
    return syscall::eplan9
}

function (mutable fd: &NetFD).close_write() -> Error {
    if not fd.ok() {
        return syscall::einval
    }
    return syscall::eplan9
}

export function (mutable fd: &NetFD).close() -> Error {
    {
        let err = fd.pfd.close()
        if err != nil {
            return err
        }
    }
    if not fd.ok() {
        return syscall::einval
    }
    if fd.net == "tcp" {
        let (_, err) = fd.ctl.write_string("close")
        if err != nil {
            return err
        }
    }
    if fd.net == "udp" {
        fd.set_read_deadline(time::now().add(-time::HOUR))
    }
    let mutable err = fd.ctl.close()
    if fd.data != nil {
        {
            let err1 = fd.data.close()
            if err1 != nil and err == nil {
                err = err1
            }
        }
    }
    if fd.listen != nil {
        {
            let err1 = fd.listen.close()
            if err1 != nil and err == nil {
                err = err1
            }
        }
    }
    fd.ctl = nil
    fd.data = nil
    fd.listen = nil
    return err
}

// This method is only called via Conn.
function (mutable fd: &NetFD).dup() -> (&os::File, Error) {
    if not fd.ok() or fd.data == nil {
        return (nil, syscall::einval)
    }
    return fd.file_inner(fd.data, fd.dir + "/data")
}

function (mutable l: &TCPListener).dup() -> (&os::File, Error) {
    if not l.fd.ok() {
        return (nil, syscall::einval)
    }
    return l.fd.file_inner(l.fd.ctl, l.fd.dir + "/ctl")
}

function (fd: &NetFD).file_inner(mutable f: &os::File, s: string) -> (&os::File, Error) {
    let (dfd, err) = syscall::dup(f.fd() as integer, -1)
    if err != nil {
        return (nil, os::new_syscall_error("dup", err))
    }
    return (os::new_file(dfd as uintptr, s), nil)
}

function set_read_buffer(fd: &NetFD, bytes: integer) -> Error {
    return syscall::eplan9
}

function set_write_buffer(fd: &NetFD, bytes: integer) -> Error {
    return syscall::eplan9
}

export function (mutable fd: &NetFD).set_deadline(t: time::Time) -> Error {
    return fd.pfd.set_deadline(t)
}

export function (mutable fd: &NetFD).set_read_deadline(t: time::Time) -> Error {
    return fd.pfd.set_read_deadline(t)
}

export function (mutable fd: &NetFD).set_write_deadline(t: time::Time) -> Error {
    return fd.pfd.set_write_deadline(t)
}
