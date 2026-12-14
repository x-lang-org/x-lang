// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix

// Translated from go1.27.5 src/net/fd_unix.go
module net

import context
import internal.poll
import os
import runtime
import syscall
import unsafe as _

const READ_SYSCALL_NAME = "read"

const READ_FROM_SYSCALL_NAME = "recvfrom"

const READ_MSG_SYSCALL_NAME = "recvmsg"

const WRITE_SYSCALL_NAME = "write"

const WRITE_TO_SYSCALL_NAME = "sendto"

const WRITE_MSG_SYSCALL_NAME = "sendmsg"

function new_fd(sysfd: integer, family: integer, sotype: integer, net: string) -> &NetFD {
    return &NetFD {
        pfd: poll::FD { sysfd: sysfd, is_stream: sotype == syscall::SOCK_STREAM, zero_read_is_eof: sotype != syscall::SOCK_DGRAM and sotype != syscall::SOCK_RAW },
        family: family,
        sotype: sotype,
        net: net,
    }
}

function (mutable fd: &NetFD).init() -> Error {
    return fd.pfd.init(fd.net, true)
}

function (mutable fd: &NetFD).connect(ctx: context::Context, la: syscall::Sockaddr, ra: syscall::Sockaddr) -> (syscall::Sockaddr, Error) {
    let mutable ret: Error = nil
    {
        let err = connect_func(fd.pfd.sysfd, ra)
        when err is {
            syscall::EINPROGRESS | syscall::EALREADY | syscall::EINTR => {
            }
            nil | syscall::EISCONN => {
                wait race {
                    ctx.done().receive() => {
                        return (nil, map_err(ctx.err()))
                    }
                    _ => {
                    }
                }
                {
                    let err = fd.pfd.init(fd.net, true)
                    if err != nil {
                        return (nil, err)
                    }
                }
                runtime::keep_alive(fd)
                return (nil, nil)
            }
            syscall::EINVAL => {
                if runtime::GOOS == "solaris" or runtime::GOOS == "illumos" {
                    return (nil, nil)
                }
                {
                    return (nil, os::new_syscall_error("connect", err))
                }
            }
            _ => {
                return (nil, os::new_syscall_error("connect", err))
            }
        }
    }
    {
        let err = fd.pfd.init(fd.net, true)
        if err != nil {
            return (nil, err)
        }
    }
    let ctx_done = ctx.done()
    if ctx_done != nil {
        {
            let (deadline, has_deadline) = ctx.deadline()
            if has_deadline {
                fd.pfd.set_write_deadline(deadline)
                defer fd.pfd.set_write_deadline(no_deadline)
            }
        }
        let test_hook_canceled_dial_1 = test_hook_canceled_dial
        let stop = context::after_func(ctx, function() {
            _ = fd.pfd.set_write_deadline(a_long_time_ago)
            test_hook_canceled_dial_1()
        })
        defer function() {
            if not stop() and ret == nil {
                ret = map_err(ctx.err())
            }
        }()
    }
    loop {
        {
            let err = fd.pfd.wait_write()
            if err != nil {
                wait race {
                    ctx_done.receive() => {
                        return (nil, map_err(ctx.err()))
                    }
                    _ => {
                    }
                }
                return (nil, err)
            }
        }
        let (nerr, err) = getsockopt_int_func(fd.pfd.sysfd, syscall::SOL_SOCKET, syscall::SO_ERROR)
        if err != nil {
            return (nil, os::new_syscall_error("getsockopt", err))
        }
        {
            let err = nerr as syscall::Errno
            when err is {
                syscall::EINPROGRESS | syscall::EALREADY | syscall::EINTR => {
                }
                syscall::EISCONN => {
                    return (nil, nil)
                }
                0 as syscall::Errno => {
                    {
                        let (rsa, err) = syscall::getpeername(fd.pfd.sysfd)
                        if err == nil {
                            return (rsa, nil)
                        }
                    }
                }
                _ => {
                    return (nil, os::new_syscall_error("connect", err))
                }
            }
        }
        runtime::keep_alive(fd)
    }
}

function (mutable fd: &NetFD).accept() -> (&NetFD, Error) {
    let mutable netfd: &NetFD = nil
    let mutable err: Error = nil
    let mutable d: integer = 0
    let mutable rsa: syscall::Sockaddr = nil
    let mutable errcall: string = ""
    (d, rsa, errcall, err) = fd.pfd.accept()
    if err != nil {
        if errcall != "" {
            err = wrap_syscall_error(errcall, err)
        }
        return (nil, err)
    }
    netfd = new_fd(d, fd.family, fd.sotype, fd.net)
    {
        err = netfd.init()
        if err != nil {
            netfd.close()
            return (nil, err)
        }
    }
    let (lsa, _) = syscall::getsockname(netfd.pfd.sysfd)
    netfd.set_addr(netfd.addr_func()(lsa), netfd.addr_func()(rsa))
    return (netfd, nil)
}

//go:linkname new_unix_file net.newUnixFile
// Defined in os package.
extern function new_unix_file(fd: integer, name: string) -> &os::File

function (mutable fd: &NetFD).dup() -> (&os::File, Error) {
    let mutable err: Error = nil
    let mutable ns: integer = 0
    let mutable call: string = ""
    (ns, call, err) = fd.pfd.dup()
    if err != nil {
        if call != "" {
            err = os::new_syscall_error(call, err)
        }
        return (nil, err)
    }
    return (new_unix_file(ns, fd.name()), nil)
}
