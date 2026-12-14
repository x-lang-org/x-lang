// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build wasip1

// Translated from go1.27.5 src/net/file_wasip1.go
module net

import os
import syscall
import unsafe as _

//go:linkname file_listener_inner net.fileListener
function file_listener_inner(mutable f: &os::File) -> (Listener, Error) {
    let (filetype, mutable err) = fd_fdstat_get_type(f.poll_fd().sysfd)
    if err != nil {
        return (nil, err)
    }
    let mutable net: string = ""
    (net, err) = file_listen_net(filetype)
    if err != nil {
        return (nil, err)
    }
    let mutable pfd = f.poll_fd().copy()
    let mutable fd = new_poll_fd(net, pfd)
    {
        let err = fd.init()
        if err != nil {
            pfd.close()
            return (nil, err)
        }
    }
    return (new_file_listener(fd), nil)
}

//go:linkname file_conn_inner net.fileConn
function file_conn_inner(mutable f: &os::File) -> (Conn, Error) {
    let (filetype, mutable err) = fd_fdstat_get_type(f.poll_fd().sysfd)
    if err != nil {
        return (nil, err)
    }
    let mutable net: string = ""
    (net, err) = file_conn_net(filetype)
    if err != nil {
        return (nil, err)
    }
    let mutable pfd = f.poll_fd().copy()
    let mutable fd = new_poll_fd(net, pfd)
    {
        let err = fd.init()
        if err != nil {
            pfd.close()
            return (nil, err)
        }
    }
    return (new_file_conn(fd), nil)
}

//go:linkname file_packet_conn_inner net.filePacketConn
function file_packet_conn_inner(f: &os::File) -> (PacketConn, Error) {
    return (nil, syscall::ENOPROTOOPT)
}

//go:linkname file_listen_net net.fileListenNet
function file_listen_net(filetype: syscall::Filetype) -> (string, Error) {
    when filetype is {
        syscall::FILETYPE_SOCKET_STREAM => {
            return ("tcp", nil)
        }
        syscall::FILETYPE_SOCKET_DGRAM => {
            return ("", syscall::EOPNOTSUPP)
        }
        _ => {
            return ("", syscall::ENOTSOCK)
        }
    }
}

//go:linkname file_conn_net net.fileConnNet
function file_conn_net(filetype: syscall::Filetype) -> (string, Error) {
    when filetype is {
        syscall::FILETYPE_SOCKET_STREAM => {
            return ("tcp", nil)
        }
        syscall::FILETYPE_SOCKET_DGRAM => {
            return ("udp", nil)
        }
        _ => {
            return ("", syscall::ENOTSOCK)
        }
    }
}

//go:linkname new_file_listener net.newFileListener
function new_file_listener(fd: &NetFD) -> Listener {
    when fd.net is {
        "tcp" => {
            return &TCPListener { fd: fd }
        }
        _ => {
            panic("unsupported network for file listener: " + fd.net)
        }
    }
}

//go:linkname new_file_conn net.newFileConn
function new_file_conn(fd: &NetFD) -> Conn {
    when fd.net is {
        "tcp" => {
            return &TCPConn { conn: Conn_inner { fd: fd } }
        }
        "udp" => {
            return &UDPConn { conn: Conn_inner { fd: fd } }
        }
        _ => {
            panic("unsupported network for file connection: " + fd.net)
        }
    }
}

// This helper is implemented in the syscall package. It means we don't have
// to redefine the fd_fdstat_get host import or the fdstat struct it
// populates.
//go:linkname fd_fdstat_get_type syscall.fd_fdstat_get_type
extern function fd_fdstat_get_type(fd: integer) -> (uint8, Error)
