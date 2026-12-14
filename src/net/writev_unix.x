// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix

// Translated from go1.27.5 src/net/writev_unix.go
module net

import runtime
import syscall

function (mutable c: &Conn_inner).write_buffers(v: &Buffers) -> (int64, Error) {
    if not c.ok() {
        return (0, syscall::EINVAL)
    }
    let (n, err) = c.fd.write_buffers(v)
    if err != nil {
        return (n, &OpError { op: "writev", net: c.fd.net, source: c.fd.laddr, addr: c.fd.raddr, err: err })
    }
    return (n, nil)
}

function (mutable fd: &NetFD).write_buffers(v: &Buffers) -> (int64, Error) {
    let mutable n: int64 = 0
    let mutable err: Error = nil
    (n, err) = fd.pfd.writev(v as &[[byte]])
    runtime::keep_alive(fd)
    return (n, wrap_syscall_error("writev", err))
}
