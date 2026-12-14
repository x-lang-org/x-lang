// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix || windows

// Translated from go1.27.5 src/net/sock_posix.go
module net

import context
import internal.poll
import os
import syscall

// socket returns a network file descriptor that is ready for
// asynchronous I/O using the network poller.
function socket(ctx: context::Context, net: string, family: integer, sotype: integer, proto: integer, ipv6only: boolean, laddr: Sockaddr, raddr: Sockaddr, ctrl_ctx_fn: (context::Context, string, string, syscall::RawConn) -> Error) -> (&NetFD, Error) {
    let mutable fd: &NetFD = nil
    let mutable err: Error = nil
    let mutable s: syscall::Handle = 0
    (s, err) = sys_socket(family, sotype, proto)
    if err != nil {
        return (nil, err)
    }
    {
        err = set_default_sockopts(s, family, sotype, ipv6only)
        if err != nil {
            poll::close_func(s)
            return (nil, err)
        }
    }
    fd = new_fd(s, family, sotype, net)
    if laddr != nil and raddr == nil {
        when sotype is {
            syscall::SOCK_STREAM | syscall::SOCK_SEQPACKET => {
                {
                    let err = fd.listen_stream(ctx, laddr, listener_backlog(), ctrl_ctx_fn)
                    if err != nil {
                        fd.close()
                        return (nil, err)
                    }
                }
                return (fd, nil)
            }
            syscall::SOCK_DGRAM => {
                {
                    let err = fd.listen_datagram(ctx, laddr, ctrl_ctx_fn)
                    if err != nil {
                        fd.close()
                        return (nil, err)
                    }
                }
                return (fd, nil)
            }
        }
    }
    {
        let err = fd.dial(ctx, laddr, raddr, ctrl_ctx_fn)
        if err != nil {
            fd.close()
            return (nil, err)
        }
    }
    return (fd, nil)
}

function (fd: &NetFD).ctrl_network() -> string {
    when fd.net is {
        "unix" | "unixgram" | "unixpacket" => {
            return fd.net
        }
    }
    when fd.net[fd.net.length() - 1] is {
        '4' | '6' => {
            return fd.net
        }
    }
    if fd.family == syscall::AF_INET {
        return fd.net + "4"
    }
    return fd.net + "6"
}

function (mutable fd: &NetFD).dial(ctx: context::Context, laddr: Sockaddr, raddr: Sockaddr, ctrl_ctx_fn: (context::Context, string, string, syscall::RawConn) -> Error) -> Error {
    let mutable c: &RawConn = nil
    if ctrl_ctx_fn != nil {
        c = new_raw_conn(fd)
        let mutable ctrl_addr: string = ""
        if raddr != nil {
            ctrl_addr = raddr.string()
        } else if laddr != nil {
            ctrl_addr = laddr.string()
        }
        {
            let err = ctrl_ctx_fn(ctx, fd.ctrl_network(), ctrl_addr, c)
            if err != nil {
                return err
            }
        }
    }
    let mutable lsa: syscall::Sockaddr = nil
    let mutable err: Error = nil
    if laddr != nil {
        {
            (lsa, err) = laddr.sockaddr(fd.family)
            if err != nil {
                return err
            } else if lsa != nil {
                {
                    err = syscall::bind(fd.pfd.sysfd, lsa)
                    if err != nil {
                        return os::new_syscall_error("bind", err)
                    }
                }
            }
        }
    }
    let mutable rsa: syscall::Sockaddr = nil
    let mutable crsa: syscall::Sockaddr = nil
    if raddr != nil {
        {
            (rsa, err) = raddr.sockaddr(fd.family)
            if err != nil {
                return err
            }
        }
        {
            (crsa, err) = fd.connect(ctx, lsa, rsa)
            if err != nil {
                return err
            }
        }
        fd.is_connected = true
    } else {
        {
            let err = fd.init()
            if err != nil {
                return err
            }
        }
    }
    (lsa, _) = syscall::getsockname(fd.pfd.sysfd)
    if crsa != nil {
        fd.set_addr(fd.addr_func()(lsa), fd.addr_func()(crsa))
    } else {
        {
            (rsa, _) = syscall::getpeername(fd.pfd.sysfd)
            if rsa != nil {
                fd.set_addr(fd.addr_func()(lsa), fd.addr_func()(rsa))
            } else {
                fd.set_addr(fd.addr_func()(lsa), raddr)
            }
        }
    }
    return nil
}

function (mutable fd: &NetFD).listen_stream(ctx: context::Context, laddr: Sockaddr, backlog: integer, ctrl_ctx_fn: (context::Context, string, string, syscall::RawConn) -> Error) -> Error {
    let mutable err: Error = nil
    {
        err = set_default_listener_sockopts(fd.pfd.sysfd)
        if err != nil {
            return err
        }
    }
    let mutable lsa: syscall::Sockaddr = nil
    {
        (lsa, err) = laddr.sockaddr(fd.family)
        if err != nil {
            return err
        }
    }
    if ctrl_ctx_fn != nil {
        let c = new_raw_conn(fd)
        {
            let err = ctrl_ctx_fn(ctx, fd.ctrl_network(), laddr.string(), c)
            if err != nil {
                return err
            }
        }
    }
    {
        err = syscall::bind(fd.pfd.sysfd, lsa)
        if err != nil {
            return os::new_syscall_error("bind", err)
        }
    }
    {
        err = listen_func(fd.pfd.sysfd, backlog)
        if err != nil {
            return os::new_syscall_error("listen", err)
        }
    }
    {
        err = fd.init()
        if err != nil {
            return err
        }
    }
    (lsa, _) = syscall::getsockname(fd.pfd.sysfd)
    fd.set_addr(fd.addr_func()(lsa), nil)
    return nil
}

function (mutable fd: &NetFD).listen_datagram(ctx: context::Context, mutable laddr: Sockaddr, ctrl_ctx_fn: (context::Context, string, string, syscall::RawConn) -> Error) -> Error {
    when laddr is {
        &UDPAddr as addr => {
            if addr.ip != nil and addr.ip.is_multicast() {
                {
                    let err = set_default_multicast_sockopts(fd.pfd.sysfd)
                    if err != nil {
                        return err
                    }
                }
                let mutable addr = *addr
                when fd.family is {
                    syscall::AF_INET => {
                        addr.ip = i_pv4zero
                    }
                    syscall::AF_INET6 => {
                        addr.ip = i_pv6unspecified
                    }
                }
                laddr = &addr
            }
        }
    }
    let mutable err: Error = nil
    let mutable lsa: syscall::Sockaddr = nil
    {
        (lsa, err) = laddr.sockaddr(fd.family)
        if err != nil {
            return err
        }
    }
    if ctrl_ctx_fn != nil {
        let c = new_raw_conn(fd)
        {
            let err = ctrl_ctx_fn(ctx, fd.ctrl_network(), laddr.string(), c)
            if err != nil {
                return err
            }
        }
    }
    {
        err = syscall::bind(fd.pfd.sysfd, lsa)
        if err != nil {
            return os::new_syscall_error("bind", err)
        }
    }
    {
        err = fd.init()
        if err != nil {
            return err
        }
    }
    (lsa, _) = syscall::getsockname(fd.pfd.sysfd)
    fd.set_addr(fd.addr_func()(lsa), nil)
    return nil
}
