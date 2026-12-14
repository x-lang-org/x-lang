// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix || js || wasip1 || windows

// Translated from go1.27.5 src/net/tcpsock_posix.go
module net

import context
import io
import os
import syscall

function sockaddr_to_tcp(sa: syscall::Sockaddr) -> Addr {
    when sa is {
        &syscall::SockaddrInet4 as sa => {
            return &TCPAddr { ip: sa.addr[0..], port: sa.port }
        }
        &syscall::SockaddrInet6 as sa => {
            return &TCPAddr { ip: sa.addr[0..], port: sa.port, zone: zone_cache.name(sa.zone_id as integer) }
        }
    }
    return nil
}

function (a: &TCPAddr).family() -> integer {
    if a == nil or a.ip.length() <= I_PV4LEN {
        return syscall::AF_INET
    }
    if a.ip.to4() != nil {
        return syscall::AF_INET
    }
    return syscall::AF_INET6
}

function (a: &TCPAddr).sockaddr(family: integer) -> (syscall::Sockaddr, Error) {
    if a == nil {
        return (nil, nil)
    }
    return ip_to_sockaddr(family, a.ip, a.port, a.zone)
}

function (a: &TCPAddr).to_local(net: string) -> Sockaddr {
    return &TCPAddr { ip: loopback_ip(net), port: a.port, zone: a.zone }
}

function (c: &TCPConn).read_from_inner(r: io::Reader) -> (int64, Error) {
    {
        let (n, err, handled) = splice_from(c.conn.fd, r)
        if handled {
            return (n, err)
        }
    }
    {
        let (n, err, handled) = send_file(c.conn.fd, r)
        if handled {
            return (n, err)
        }
    }
    return generic_read_from(c, r)
}

function (c: &TCPConn).write_to_inner(w: io::Writer) -> (int64, Error) {
    {
        let (n, err, handled) = splice_to(w, c.conn.fd)
        if handled {
            return (n, err)
        }
    }
    return generic_write_to(c, w)
}

function (mutable sd: &SysDialer).dial_tcp(ctx: context::Context, laddr: &TCPAddr, raddr: &TCPAddr) -> (&TCPConn, Error) {
    {
        let h = sd.test_hook_dial_tcp
        if h != nil {
            return h(ctx, sd.network, laddr, raddr)
        }
    }
    {
        let h = test_hook_dial_tcp
        if h != nil {
            return h(ctx, sd.network, laddr, raddr)
        }
    }
    return sd.do_dial_tcp(ctx, laddr, raddr)
}

function (mutable sd: &SysDialer).do_dial_tcp(ctx: context::Context, laddr: &TCPAddr, raddr: &TCPAddr) -> (&TCPConn, Error) {
    return sd.do_dial_tcp_proto(ctx, laddr, raddr, 0)
}

function (sd: &SysDialer).do_dial_tcp_proto(ctx: context::Context, laddr: &TCPAddr, raddr: &TCPAddr, proto: integer) -> (&TCPConn, Error) {
    let mutable ctrl_ctx_fn = sd.dialer.control_context
    if ctrl_ctx_fn == nil and sd.dialer.control != nil {
        ctrl_ctx_fn = function(ctx: context::Context, network: string, address: string, c: syscall::RawConn) -> Error {
            return sd.dialer.control(network, address, c)
        }
    }
    let (mutable fd, mutable err) = internet_socket(ctx, sd.network, laddr, raddr, syscall::SOCK_STREAM, proto, "dial", ctrl_ctx_fn)
    {
        let mutable i = 0
        while i < 2 and (laddr == nil or laddr.port == 0) and (self_connect(fd, err) or spurious_enotavail(err)) {
            if err == nil {
                fd.close()
            }
            (fd, err) = internet_socket(ctx, sd.network, laddr, raddr, syscall::SOCK_STREAM, proto, "dial", ctrl_ctx_fn)
            i += 1
        }
    }
    if err != nil {
        return (nil, err)
    }
    return (new_tcp_conn(fd, sd.dialer.keep_alive, sd.dialer.keep_alive_config, test_pre_hook_set_keep_alive, test_hook_set_keep_alive), nil)
}

function self_connect(fd: &NetFD, err: Error) -> boolean {
    if err != nil {
        return false
    }
    if fd.laddr == nil or fd.raddr == nil {
        return true
    }
    let l = assert_as<&TCPAddr>(fd.laddr)
    let r = assert_as<&TCPAddr>(fd.raddr)
    return l.port == r.port and l.ip.equal(r.ip)
}

function spurious_enotavail(mutable err: Error) -> boolean {
    {
        let (op, ok) = try_as<&OpError>(err)
        if ok {
            err = op.err
        }
    }
    {
        let (sys, ok) = try_as<&os::SyscallError>(err)
        if ok {
            err = sys.err
        }
    }
    return err == syscall::EADDRNOTAVAIL
}

function (ln: &TCPListener).ok() -> boolean {
    return ln != nil and ln.fd != nil
}

function (mutable ln: &TCPListener).accept_inner() -> (&TCPConn, Error) {
    let (fd, err) = ln.fd.accept()
    if err != nil {
        return (nil, err)
    }
    return (new_tcp_conn(fd, ln.lc.keep_alive, ln.lc.keep_alive_config, test_pre_hook_set_keep_alive, test_hook_set_keep_alive), nil)
}

function (mutable ln: &TCPListener).close_inner() -> Error {
    return ln.fd.close()
}

function (mutable ln: &TCPListener).file_inner() -> (&os::File, Error) {
    let (f, err) = ln.fd.fake_net_fd.dup()
    if err != nil {
        return (nil, err)
    }
    return (f, nil)
}

function (mutable sl: &SysListener).listen_tcp(ctx: context::Context, laddr: &TCPAddr) -> (&TCPListener, Error) {
    return sl.listen_tcp_proto(ctx, laddr, 0)
}

function (sl: &SysListener).listen_tcp_proto(ctx: context::Context, laddr: &TCPAddr, proto: integer) -> (&TCPListener, Error) {
    let mutable ctrl_ctx_fn: (context::Context, string, string, syscall::RawConn) -> Error = nil
    if sl.listen_config.control != nil {
        ctrl_ctx_fn = function(ctx: context::Context, network: string, address: string, c: syscall::RawConn) -> Error {
            return sl.listen_config.control(network, address, c)
        }
    }
    let (fd, err) = internet_socket(ctx, sl.network, laddr, nil, syscall::SOCK_STREAM, proto, "listen", ctrl_ctx_fn)
    if err != nil {
        return (nil, err)
    }
    return (&TCPListener { fd: fd, lc: sl.listen_config }, nil)
}
