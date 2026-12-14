// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/file_plan9.go
module net

import errors
import io
import os
import syscall

function (mutable fd: &NetFD).status(ln: integer) -> (string, Error) {
    if not fd.ok() {
        return ("", syscall::einval)
    }
    let (mutable status, mutable err) = os::open(fd.dir + "/status")
    if err != nil {
        return ("", err)
    }
    defer status.close()
    let buf = ([byte])::with_length(ln)
    let mutable n: integer = 0
    (n, err) = io::read_full(status, buf[..])
    if err != nil {
        return ("", err)
    }
    return (buf[..<n] as string, nil)
}

function new_file_fd(mutable f: &os::File) -> (&NetFD, Error) {
    let mutable err: Error = nil
    let mutable ctl: &os::File = nil
    let close = function(fd: integer) {
        if err != nil {
            syscall::close(fd)
        }
    }
    let mutable path: string = ""
    (path, err) = syscall::fd2path(f.fd() as integer)
    if err != nil {
        return (nil, os::new_syscall_error("fd2path", err))
    }
    let comp = split_at_bytes(path, "/")
    let n = comp.length()
    if n < 3 or comp[0][0..<3] != "net" {
        return (nil, syscall::eplan9)
    }
    let mutable name = comp[2]
    {
        let file = comp[n - 1]
        when file is {
            "ctl" | "clone" => {
                let (fd, mutable err) = syscall::dup(f.fd() as integer, -1)
                if err != nil {
                    return (nil, os::new_syscall_error("dup", err))
                }
                defer close(fd)
                let dir = netdir + "/" + comp[n - 2]
                ctl = os::new_file(fd as uintptr, dir + "/" + file)
                ctl.seek(0, io::SEEK_START)
                let buf: [byte; 16] = ([byte; 16])::zero()
                let mutable n: integer = 0
                (n, err) = ctl.read(buf[..])
                if err != nil {
                    return (nil, err)
                }
                name = buf[..<n] as string
            }
            _ => {
                if comp.length() < 4 {
                    return (nil, errors::new("could not find control file for connection"))
                }
                let dir = netdir + "/" + comp[1] + "/" + name
                (ctl, err) = os::open_file(dir + "/ctl", os::O_RDWR, 0)
                if err != nil {
                    return (nil, err)
                }
                defer close(ctl.fd() as integer)
            }
        }
    }
    let dir = netdir + "/" + comp[1] + "/" + name
    let mutable laddr: Addr = nil
    (laddr, err) = read_plan9_addr(comp[1], dir + "/local")
    if err != nil {
        return (nil, err)
    }
    return (new_fd(comp[1], name, nil, ctl, nil, laddr, nil), nil)
}

function file_conn_inner(f: &os::File) -> (Conn, Error) {
    let (mutable fd, mutable err) = new_file_fd(f)
    if err != nil {
        return (nil, err)
    }
    if not fd.ok() {
        return (nil, syscall::einval)
    }
    (fd.data, err) = os::open_file(fd.dir + "/data", os::O_RDWR, 0)
    if err != nil {
        return (nil, err)
    }
    when fd.laddr is {
        &TCPAddr => {
            return (new_tcp_conn(fd, DEFAULT_TCP_KEEP_ALIVE_IDLE, KeepAliveConfig {}, test_pre_hook_set_keep_alive, test_hook_set_keep_alive), nil)
        }
        &UDPAddr => {
            return (new_udp_conn(fd), nil)
        }
    }
    return (nil, syscall::eplan9)
}

function file_listener_inner(f: &os::File) -> (Listener, Error) {
    let (mutable fd, mutable err) = new_file_fd(f)
    if err != nil {
        return (nil, err)
    }
    when fd.laddr is {
        &TCPAddr => {
        }
        _ => {
            return (nil, syscall::eplan9)
        }
    }
    let mutable s: string = ""
    (s, err) = fd.status("Listen".length())
    if err != nil {
        return (nil, err)
    }
    if s != "Listen" {
        return (nil, errors::new("file does not represent a listener"))
    }
    return (&TCPListener { fd: fd }, nil)
}

function file_packet_conn_inner(f: &os::File) -> (PacketConn, Error) {
    return (nil, syscall::eplan9)
}
