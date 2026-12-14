// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/splice_linux.go
module net

import internal.poll
import io

let poll_splice = poll::splice

// splice_from transfers data from r to c using the splice system call to minimize
// copies from and to userspace. c must be a TCP connection.
// Currently, spliceFrom is only enabled if r is a TCP or a stream-oriented Unix connection.
// If spliceFrom returns handled == false, it has performed no work.
function splice_from(mutable c: &NetFD, mutable r: io::Reader) -> (int64, Error, boolean) {
    let mutable written: int64 = 0
    let mutable err: Error = nil
    let mutable handled: boolean = false
    let mutable remain: int64 = (1 << 63) - 1
    let (mutable lr, ok) = try_as<&io::LimitedReader>(r)
    if ok {
        (remain, r) = (lr.n, lr.r)
        if remain <= 0 {
            return (0, nil, true)
        }
    }
    let mutable s: &NetFD = nil
    when r is {
        &TCPConn as v => {
            s = v.conn.fd
        }
        TcpConnWithoutWriteTo as v => {
            s = v.tcp_conn.conn.fd
        }
        &UnixConn as v => {
            if v.conn.fd.net != "unix" {
                return (0, nil, false)
            }
            s = v.conn.fd
        }
        _ => {
            return (0, nil, false)
        }
    }
    (written, handled, err) = poll_splice(&c.pfd, &s.pfd, remain)
    if lr != nil {
        lr.n -= written
    }
    return (written, wrap_syscall_error("splice", err), handled)
}

// splice_to transfers data from c to w using the splice system call to minimize
// copies from and to userspace. c must be a TCP connection.
// Currently, spliceTo is only enabled if w is a stream-oriented Unix connection.
// If spliceTo returns handled == false, it has performed no work.
function splice_to(w: io::Writer, mutable c: &NetFD) -> (int64, Error, boolean) {
    let mutable written: int64 = 0
    let mutable err: Error = nil
    let mutable handled: boolean = false
    let (mutable uc, ok) = try_as<&UnixConn>(w)
    if not ok or uc.conn.fd.net != "unix" {
        return (written, err, handled)
    }
    (written, handled, err) = poll_splice(&uc.conn.fd.pfd, &c.pfd, (1 << 63) - 1)
    return (written, wrap_syscall_error("splice", err), handled)
}
