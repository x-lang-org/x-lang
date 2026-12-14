// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build aix || dragonfly || freebsd || illumos || linux || netbsd

// Translated from go1.27.5 src/net/tcpsockopt_unix.go
module net

import runtime
import syscall
import time

function set_keep_alive_idle(mutable fd: &NetFD, mutable d: time::Duration) -> Error {
    if d == 0 {
        d = DEFAULT_TCP_KEEP_ALIVE_IDLE
    } else if d < 0 {
        return nil
    }
    let secs = round_duration_up(d, time::SECOND) as integer
    let err = fd.pfd.setsockopt_int(syscall::IPPROTO_TCP, syscall::TCP_KEEPIDLE, secs)
    runtime::keep_alive(fd)
    return wrap_syscall_error("setsockopt", err)
}

function set_keep_alive_interval(mutable fd: &NetFD, mutable d: time::Duration) -> Error {
    if d == 0 {
        d = DEFAULT_TCP_KEEP_ALIVE_INTERVAL
    } else if d < 0 {
        return nil
    }
    let secs = round_duration_up(d, time::SECOND) as integer
    let err = fd.pfd.setsockopt_int(syscall::IPPROTO_TCP, syscall::TCP_KEEPINTVL, secs)
    runtime::keep_alive(fd)
    return wrap_syscall_error("setsockopt", err)
}

function set_keep_alive_count(mutable fd: &NetFD, mutable n: integer) -> Error {
    if n == 0 {
        n = DEFAULT_TCP_KEEP_ALIVE_COUNT
    } else if n < 0 {
        return nil
    }
    let err = fd.pfd.setsockopt_int(syscall::IPPROTO_TCP, syscall::TCP_KEEPCNT, n)
    runtime::keep_alive(fd)
    return wrap_syscall_error("setsockopt", err)
}
