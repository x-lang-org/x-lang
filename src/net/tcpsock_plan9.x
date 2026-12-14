// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/tcpsock_plan9.go
module net

import context
import io
import os

function (c: &TCPConn).read_from_inner(r: io::Reader) -> (int64, Error) {
    return generic_read_from(c, r)
}

function (c: &TCPConn).write_to_inner(w: io::Writer) -> (int64, Error) {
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

function (sd: &SysDialer).do_dial_tcp(ctx: context::Context, mutable laddr: &TCPAddr, raddr: &TCPAddr) -> (&TCPConn, Error) {
    when sd.network is {
        "tcp4" => {
            if laddr != nil and laddr.ip.length() != 0 and laddr.ip.to4() == nil {
                return (nil, &AddrError { err: "non-IPv4 local address", addr: laddr.string() })
            }
        }
        "tcp" | "tcp6" => {
        }
        _ => {
            return (nil, sd.network as UnknownNetworkError)
        }
    }
    if raddr == nil {
        return (nil, err_missing_address)
    }
    let (fd, err) = dial_plan9(ctx, sd.network, laddr, raddr)
    if err != nil {
        return (nil, err)
    }
    return (new_tcp_conn(fd, sd.dialer.keep_alive, sd.dialer.keep_alive_config, test_pre_hook_set_keep_alive, test_hook_set_keep_alive), nil)
}

function (ln: &TCPListener).ok() -> boolean {
    return ln != nil and ln.fd != nil and ln.fd.ctl != nil
}

function (mutable ln: &TCPListener).accept_inner() -> (&TCPConn, Error) {
    let (fd, err) = ln.fd.accept_plan9()
    if err != nil {
        return (nil, err)
    }
    return (new_tcp_conn(fd, ln.lc.keep_alive, ln.lc.keep_alive_config, test_pre_hook_set_keep_alive, test_hook_set_keep_alive), nil)
}

function (mutable ln: &TCPListener).close_inner() -> Error {
    {
        let err = ln.fd.pfd.close()
        if err != nil {
            return err
        }
    }
    {
        let (_, err) = ln.fd.ctl.write_string("hangup")
        if err != nil {
            ln.fd.ctl.close()
            return err
        }
    }
    {
        let err = ln.fd.ctl.close()
        if err != nil {
            return err
        }
    }
    return nil
}

function (mutable ln: &TCPListener).file_inner() -> (&os::File, Error) {
    let (f, err) = ln.dup()
    if err != nil {
        return (nil, err)
    }
    return (f, nil)
}

function (sl: &SysListener).listen_tcp(ctx: context::Context, laddr: &TCPAddr) -> (&TCPListener, Error) {
    let (fd, err) = listen_plan9(ctx, sl.network, laddr)
    if err != nil {
        return (nil, err)
    }
    return (&TCPListener { fd: fd, lc: sl.listen_config }, nil)
}
