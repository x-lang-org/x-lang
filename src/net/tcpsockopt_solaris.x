// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !illumos

// Translated from go1.27.5 src/net/tcpsockopt_solaris.go
module net

import internal.syscall.unix
import runtime
import syscall
import time

const SYS_TCP_KEEPIDLE = 0x1D

const SYS_TCP_KEEPINTVL = 0x1E

const SYS_TCP_KEEPCNT = 0x1F

function set_keep_alive_idle(mutable fd: &NetFD, mutable d: time::Duration) -> Error {
    if not unix::support_tcp_keep_alive_idle_intvl_cnt() {
        return set_keep_alive_idle_and_interval_and_count(fd, d, -1, -1)
    }
    if d == 0 {
        d = DEFAULT_TCP_KEEP_ALIVE_IDLE
    } else if d < 0 {
        return nil
    }
    let secs = round_duration_up(d, time::SECOND) as integer
    let err = fd.pfd.setsockopt_int(syscall::IPPROTO_TCP, SYS_TCP_KEEPIDLE, secs)
    runtime::keep_alive(fd)
    return wrap_syscall_error("setsockopt", err)
}

function set_keep_alive_interval(mutable fd: &NetFD, mutable d: time::Duration) -> Error {
    if not unix::support_tcp_keep_alive_idle_intvl_cnt() {
        return syscall::EPROTOTYPE
    }
    if d == 0 {
        d = DEFAULT_TCP_KEEP_ALIVE_INTERVAL
    } else if d < 0 {
        return nil
    }
    let secs = round_duration_up(d, time::SECOND) as integer
    let err = fd.pfd.setsockopt_int(syscall::IPPROTO_TCP, SYS_TCP_KEEPINTVL, secs)
    runtime::keep_alive(fd)
    return wrap_syscall_error("setsockopt", err)
}

function set_keep_alive_count(mutable fd: &NetFD, mutable n: integer) -> Error {
    if not unix::support_tcp_keep_alive_idle_intvl_cnt() {
        return syscall::EPROTOTYPE
    }
    if n == 0 {
        n = DEFAULT_TCP_KEEP_ALIVE_COUNT
    } else if n < 0 {
        return nil
    }
    let err = fd.pfd.setsockopt_int(syscall::IPPROTO_TCP, SYS_TCP_KEEPCNT, n)
    runtime::keep_alive(fd)
    return wrap_syscall_error("setsockopt", err)
}

// set_keep_alive_idle_and_interval_and_count serves for Solaris prior to 11.4 by simulating
// the TCP_KEEPIDLE, TCP_KEEPINTVL, and TCP_KEEPCNT with `TCP_KEEPALIVE_THRESHOLD` + `TCP_KEEPALIVE_ABORT_THRESHOLD`.
function set_keep_alive_idle_and_interval_and_count(mutable fd: &NetFD, mutable idle: time::Duration, mutable interval: time::Duration, mutable count: integer) -> Error {
    if idle == 0 {
        idle = DEFAULT_TCP_KEEP_ALIVE_IDLE
    }
    if idle > 0 {
        let msecs = round_duration_up(idle, time::MILLISECOND) as integer
        let err = fd.pfd.setsockopt_int(syscall::IPPROTO_TCP, syscall::TCP_KEEPALIVE_THRESHOLD, msecs)
        runtime::keep_alive(fd)
        if err != nil {
            return wrap_syscall_error("setsockopt", err)
        }
    }
    if interval == 0 {
        interval = DEFAULT_TCP_KEEP_ALIVE_INTERVAL
    }
    if count == 0 {
        count = DEFAULT_TCP_KEEP_ALIVE_COUNT
    }
    let mutable abort_idle = (round_duration_up(interval, time::MILLISECOND) as integer) * count
    if abort_idle < 0 {
        return syscall::ENOPROTOOPT
    }
    if interval < 0 and count < 0 {
        abort_idle = -1
    }
    if abort_idle > 0 {
        let err = fd.pfd.setsockopt_int(syscall::IPPROTO_TCP, syscall::TCP_KEEPALIVE_ABORT_THRESHOLD, abort_idle)
        runtime::keep_alive(fd)
        return wrap_syscall_error("setsockopt", err)
    }
    return nil
}
