// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/fd_windows.go
module net

import context
import internal.poll
import internal.syscall.windows
import os
import runtime
import syscall
import unsafe

const READ_SYSCALL_NAME = "wsarecv"

const READ_FROM_SYSCALL_NAME = "wsarecvfrom"

const READ_MSG_SYSCALL_NAME = "wsarecvmsg"

const WRITE_SYSCALL_NAME = "wsasend"

const WRITE_TO_SYSCALL_NAME = "wsasendto"

const WRITE_MSG_SYSCALL_NAME = "wsasendmsg"

function init() {
    poll::init_wsa()
}

// can_use_connect_ex reports whether we can use the ConnectEx Windows API call
// for the given network type.
function can_use_connect_ex(net: string) -> boolean {
    when net is {
        "tcp" | "tcp4" | "tcp6" => {
            return true
        }
    }
    return false
}

function new_fd(sysfd: syscall::Handle, family: integer, sotype: integer, net: string) -> &NetFD {
    return &NetFD {
        pfd: poll::FD { sysfd: sysfd, is_stream: sotype == syscall::SOCK_STREAM, zero_read_is_eof: sotype != syscall::SOCK_DGRAM and sotype != syscall::SOCK_RAW },
        family: family,
        sotype: sotype,
        net: net,
    }
}

function (mutable fd: &NetFD).init() -> Error {
    {
        let err = fd.pfd.init(fd.net, true)
        if err != nil {
            return err
        }
    }
    when fd.net is {
        "udp" | "udp4" | "udp6" => {
            let mutable ret = 0 as uint32
            let mutable flag = 0 as uint32
            let mutable size = unsafe::sizeof(flag) as uint32
            let mutable err = syscall::wsa_ioctl(fd.pfd.sysfd, syscall::SIO_UDP_CONNRESET, (&flag) as unsafe::Pointer as &byte, size, nil, 0, &ret, nil, 0)
            if err != nil {
                return wrap_syscall_error("wsaioctl", err)
            }
            ret = 0
            flag = 0
            size = unsafe::sizeof(flag) as uint32
            err = syscall::wsa_ioctl(fd.pfd.sysfd, windows::SIO_UDP_NETRESET, (&flag) as unsafe::Pointer as &byte, size, nil, 0, &ret, nil, 0)
            if err != nil {
                return wrap_syscall_error("wsaioctl", err)
            }
        }
    }
    return nil
}

// Always returns nil for connected peer address result.
function (mutable fd: &NetFD).connect(ctx: context::Context, mutable la: syscall::Sockaddr, ra: syscall::Sockaddr) -> (syscall::Sockaddr, Error) {
    {
        let err = fd.init()
        if err != nil {
            return (nil, err)
        }
    }
    if ctx.done() != nil {
        defer fd.pfd.set_write_deadline(no_deadline)
        if ctx.err() != nil {
            fd.pfd.set_write_deadline(a_long_time_ago)
        } else {
            {
                let (deadline, ok) = ctx.deadline()
                if ok and not deadline.is_zero() {
                    fd.pfd.set_write_deadline(deadline)
                }
            }
            let done = Channel<struct {}>::new()
            let stop = context::after_func(ctx, function() {
                fd.pfd.set_write_deadline(a_long_time_ago)
                done.close()
            })
            defer function() {
                if not stop() {
                    done.receive()
                }
            }()
        }
    }
    if not can_use_connect_ex(fd.net) {
        let err = connect_func(fd.pfd.sysfd, ra)
        return (nil, os::new_syscall_error("connect", err))
    }
    if la == nil {
        when ra is {
            &syscall::SockaddrInet4 => {
                la = &syscall::SockaddrInet4 {}
            }
            &syscall::SockaddrInet6 => {
                la = &syscall::SockaddrInet6 {}
            }
            _ => {
                panic("unexpected type in connect")
            }
        }
        {
            let err = syscall::bind(fd.pfd.sysfd, la)
            if err != nil {
                return (nil, os::new_syscall_error("bind", err))
            }
        }
    }
    let mutable isloopback: boolean = false
    when ra is {
        &syscall::SockaddrInet4 as ra => {
            isloopback = ra.addr[0] == 127
        }
        &syscall::SockaddrInet6 as ra => {
            isloopback = ra.addr == i_pv6loopback as [byte; 16]
        }
        _ => {
            panic("unexpected type in connect")
        }
    }
    if isloopback {
        let mutable params = windows::TCP_INITIAL_RTO_PARAMETERS { rtt: windows::TCP_INITIAL_RTO_UNSPECIFIED_RTT, max_syn_retransmissions: 1 }
        if windows::support_tcp_initial_rto_no_syn_retransmissions() {
            params.max_syn_retransmissions = windows::TCP_INITIAL_RTO_NO_SYN_RETRANSMISSIONS
        }
        let mutable out: uint32 = 0
        _ = fd.pfd.wsa_ioctl(windows::SIO_TCP_INITIAL_RTO, (&params) as unsafe::Pointer as &byte, unsafe::sizeof(params) as uint32, nil, 0, &out, nil, 0)
    }
    {
        let mutable err = fd.pfd.connect_ex(ra)
        if err != nil {
            wait race {
                ctx.done().receive() => {
                    return (nil, map_err(ctx.err()))
                }
                _ => {
                    {
                        let (_, ok) = try_as<syscall::Errno>(err)
                        if ok {
                            err = os::new_syscall_error("connectex", err)
                        }
                    }
                    return (nil, err)
                }
            }
        }
    }
    return (nil, os::new_syscall_error("setsockopt", syscall::setsockopt(fd.pfd.sysfd, syscall::SOL_SOCKET, syscall::SO_UPDATE_CONNECT_CONTEXT, (&fd.pfd.sysfd) as unsafe::Pointer as &byte, unsafe::sizeof(fd.pfd.sysfd) as int32)))
}

function (mutable c: &Conn_inner).write_buffers(v: &Buffers) -> (int64, Error) {
    if not c.ok() {
        return (0, syscall::EINVAL)
    }
    let (n, err) = c.fd.write_buffers(v)
    if err != nil {
        return (n, &OpError { op: "wsasend", net: c.fd.net, source: c.fd.laddr, addr: c.fd.raddr, err: err })
    }
    return (n, nil)
}

function (mutable fd: &NetFD).write_buffers(buf: &Buffers) -> (int64, Error) {
    let (n, err) = fd.pfd.writev(buf as &[[byte]])
    runtime::keep_alive(fd)
    return (n, wrap_syscall_error("wsasend", err))
}

function (mutable fd: &NetFD).accept() -> (&NetFD, Error) {
    let (s, mutable rawsa, rsan, errcall, mutable err) = fd.pfd.accept(function() -> (syscall::Handle, Error) {
        return sys_socket(fd.family, fd.sotype, 0)
    })
    if err != nil {
        if errcall != "" {
            err = wrap_syscall_error(errcall, err)
        }
        return (nil, err)
    }
    let mutable netfd = new_fd(s, fd.family, fd.sotype, fd.net)
    {
        let err = netfd.init()
        if err != nil {
            netfd.close()
            return (nil, err)
        }
    }
    let mutable lrsa: &syscall::RawSockaddrAny = nil
    let mutable rrsa: &syscall::RawSockaddrAny = nil
    let mutable llen: int32 = 0
    let mutable rlen: int32 = 0
    syscall::get_accept_ex_sockaddrs((&rawsa[0]) as unsafe::Pointer as &byte, 0, rsan, rsan, &lrsa, &llen, &rrsa, &rlen)
    let (lsa, _) = lrsa.sockaddr()
    let (rsa, _) = rrsa.sockaddr()
    netfd.set_addr(netfd.addr_func()(lsa), netfd.addr_func()(rsa))
    return (netfd, nil)
}

//go:linkname new_windows_file net.newWindowsFile
// Defined in os package.
extern function new_windows_file(h: syscall::Handle, name: string) -> &os::File

function (mutable fd: &NetFD).dup() -> (&os::File, Error) {
    {
        let err = fd.pfd.disassociate_iocp()
        if err != nil {
            return (nil, err)
        }
    }
    let mutable h: syscall::Handle = 0
    let mutable syserr: Error = nil
    let mutable err = fd.pfd.raw_control(function(fd: uintptr) {
        (h, syserr) = dup_socket(fd as syscall::Handle)
    })
    if err == nil {
        err = syserr
    }
    if err != nil {
        return (nil, err)
    }
    return (new_windows_file(h, fd.name()), nil)
}
