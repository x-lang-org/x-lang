// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/tcpsockopt_windows.go
module net

import internal.syscall.windows
import os
import runtime
import syscall
import time
import unsafe

const DEFAULT_KEEP_ALIVE_IDLE = 2 * time::HOUR

const DEFAULT_KEEP_ALIVE_INTERVAL = time::SECOND

function set_keep_alive_idle(mutable fd: &NetFD, mutable d: time::Duration) -> Error {
    if not windows::support_tcp_keep_alive_idle() {
        return set_keep_alive_idle_and_interval(fd, d, -1)
    }
    if d == 0 {
        d = DEFAULT_TCP_KEEP_ALIVE_IDLE
    } else if d < 0 {
        return nil
    }
    let secs = round_duration_up(d, time::SECOND) as integer
    let err = fd.pfd.setsockopt_int(syscall::IPPROTO_TCP, windows::TCP_KEEPIDLE, secs)
    runtime::keep_alive(fd)
    return os::new_syscall_error("setsockopt", err)
}

function set_keep_alive_interval(mutable fd: &NetFD, mutable d: time::Duration) -> Error {
    if not windows::support_tcp_keep_alive_interval() {
        return set_keep_alive_idle_and_interval(fd, -1, d)
    }
    if d == 0 {
        d = DEFAULT_TCP_KEEP_ALIVE_INTERVAL
    } else if d < 0 {
        return nil
    }
    let secs = round_duration_up(d, time::SECOND) as integer
    let err = fd.pfd.setsockopt_int(syscall::IPPROTO_TCP, windows::TCP_KEEPINTVL, secs)
    runtime::keep_alive(fd)
    return os::new_syscall_error("setsockopt", err)
}

function set_keep_alive_count(mutable fd: &NetFD, mutable n: integer) -> Error {
    if n == 0 {
        n = DEFAULT_TCP_KEEP_ALIVE_COUNT
    } else if n < 0 {
        return nil
    }
    let err = fd.pfd.setsockopt_int(syscall::IPPROTO_TCP, windows::TCP_KEEPCNT, n)
    runtime::keep_alive(fd)
    return os::new_syscall_error("setsockopt", err)
}

// set_keep_alive_idle_and_interval serves for kernels prior to Windows 10, version 1709.
function set_keep_alive_idle_and_interval(mutable fd: &NetFD, mutable idle: time::Duration, mutable interval: time::Duration) -> Error {
    when {
        idle < 0 and interval >= 0 => {
            return syscall::WSAENOPROTOOPT
        }
        idle >= 0 and interval < 0 => {
            interval = DEFAULT_KEEP_ALIVE_INTERVAL
        }
        idle < 0 and interval < 0 => {
            return nil
        }
        idle >= 0 and interval >= 0 => {
        }
    }
    if idle == 0 {
        idle = DEFAULT_TCP_KEEP_ALIVE_IDLE
    }
    if interval == 0 {
        interval = DEFAULT_TCP_KEEP_ALIVE_INTERVAL
    }
    let tcp_keep_alive_idle = round_duration_up(idle, time::MILLISECOND) as uint32
    let tcp_keep_alive_interval = round_duration_up(interval, time::MILLISECOND) as uint32
    let mutable ka = syscall::TCPKeepalive { on_off: 1, time: tcp_keep_alive_idle, interval: tcp_keep_alive_interval }
    let mutable ret = 0 as uint32
    let size = unsafe::sizeof(ka) as uint32
    let err = fd.pfd.wsa_ioctl(syscall::SIO_KEEPALIVE_VALS, (&ka) as unsafe::Pointer as &byte, size, nil, 0, &ret, nil, 0)
    runtime::keep_alive(fd)
    return os::new_syscall_error("wsaioctl", err)
}
