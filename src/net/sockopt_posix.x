// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix || windows

// Translated from go1.27.5 src/net/sockopt_posix.go
module net

import runtime
import syscall

// Boolean to int.
function boolint(b: boolean) -> integer {
    if b {
        return 1
    }
    return 0
}

function interface_to_i_pv4_addr(mutable ifi: &Interface) -> (IP, Error) {
    if ifi == nil {
        return (i_pv4zero, nil)
    }
    let (ifat, err) = ifi.addrs()
    if err != nil {
        return (nil, err)
    }
    for ifa in ifat {
        when ifa is {
            &IPAddr as v => {
                if v.ip.to4() != nil {
                    return (v.ip, nil)
                }
            }
            &IPNet as v => {
                if v.ip.to4() != nil {
                    return (v.ip, nil)
                }
            }
        }
    }
    return (nil, err_no_such_interface)
}

function set_read_buffer(mutable fd: &NetFD, bytes: integer) -> Error {
    let err = fd.pfd.setsockopt_int(syscall::SOL_SOCKET, syscall::SO_RCVBUF, bytes)
    runtime::keep_alive(fd)
    return wrap_syscall_error("setsockopt", err)
}

function set_write_buffer(mutable fd: &NetFD, bytes: integer) -> Error {
    let err = fd.pfd.setsockopt_int(syscall::SOL_SOCKET, syscall::SO_SNDBUF, bytes)
    runtime::keep_alive(fd)
    return wrap_syscall_error("setsockopt", err)
}

function set_keep_alive(mutable fd: &NetFD, keepalive: boolean) -> Error {
    let err = fd.pfd.setsockopt_int(syscall::SOL_SOCKET, syscall::SO_KEEPALIVE, boolint(keepalive))
    runtime::keep_alive(fd)
    return wrap_syscall_error("setsockopt", err)
}

function set_linger(mutable fd: &NetFD, sec: integer) -> Error {
    let mutable l = syscall::Linger {}
    if sec >= 0 {
        l.onoff = 1
        l.linger = sec as int32
    } else {
        l.onoff = 0
        l.linger = 0
    }
    let err = fd.pfd.setsockopt_linger(syscall::SOL_SOCKET, syscall::SO_LINGER, &l)
    runtime::keep_alive(fd)
    return wrap_syscall_error("setsockopt", err)
}
