// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix || windows

// Translated from go1.27.5 src/net/file_posix.go
module net

import internal.poll
import os
import syscall

function new_file_fd(f: &os::File) -> (&NetFD, Error) {
    let (s, mutable err) = dup_file_socket(f)
    if err != nil {
        return (nil, err)
    }
    let mutable family = syscall::AF_UNSPEC
    let mutable sotype: integer = 0
    (sotype, err) = syscall::getsockopt_int(s, syscall::SOL_SOCKET, SO_TYPE)
    if err != nil {
        poll::close_func(s)
        return (nil, os::new_syscall_error("getsockopt", err))
    }
    let mutable lsa: syscall::Sockaddr = nil
    (lsa, err) = syscall::getsockname(s)
    if err != nil {
        poll::close_func(s)
        return (nil, os::new_syscall_error("getsockname", err))
    }
    let (rsa, _) = syscall::getpeername(s)
    when lsa is {
        &syscall::SockaddrInet4 => {
            family = syscall::AF_INET
        }
        &syscall::SockaddrInet6 => {
            family = syscall::AF_INET6
        }
        &syscall::SockaddrUnix => {
            family = syscall::AF_UNIX
        }
        _ => {
            poll::close_func(s)
            return (nil, syscall::EPROTONOSUPPORT)
        }
    }
    let mutable fd = new_fd(s, family, sotype, "")
    let laddr = fd.addr_func()(lsa)
    let raddr = fd.addr_func()(rsa)
    fd.net = laddr.network()
    {
        let err = fd.init()
        if err != nil {
            fd.close()
            return (nil, err)
        }
    }
    fd.set_addr(laddr, raddr)
    return (fd, nil)
}

function file_conn_inner(f: &os::File) -> (Conn, Error) {
    let (mutable fd, err) = new_file_fd(f)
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
        &IPAddr => {
            return (new_ip_conn(fd), nil)
        }
        &UnixAddr => {
            return (new_unix_conn(fd), nil)
        }
    }
    fd.close()
    return (nil, syscall::EINVAL)
}

function file_listener_inner(f: &os::File) -> (Listener, Error) {
    let (mutable fd, err) = new_file_fd(f)
    if err != nil {
        return (nil, err)
    }
    when fd.laddr is {
        &TCPAddr => {
            return (&TCPListener { fd: fd }, nil)
        }
        &UnixAddr as laddr => {
            return (&UnixListener { fd: fd, path: laddr.name, unlink: false }, nil)
        }
    }
    fd.close()
    return (nil, syscall::EINVAL)
}

function file_packet_conn_inner(f: &os::File) -> (PacketConn, Error) {
    let (mutable fd, err) = new_file_fd(f)
    if err != nil {
        return (nil, err)
    }
    when fd.laddr is {
        &UDPAddr => {
            return (new_udp_conn(fd), nil)
        }
        &IPAddr => {
            return (new_ip_conn(fd), nil)
        }
        &UnixAddr => {
            return (new_unix_conn(fd), nil)
        }
    }
    fd.close()
    return (nil, syscall::EINVAL)
}
