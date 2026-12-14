// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build linux || (darwin && !ios) || dragonfly || freebsd || solaris || windows

// Translated from go1.27.5 src/net/sendfile.go
module net

import internal.poll
import io
import syscall

let mutable test_hook_supports_sendfile: () -> boolean = nil

// send_file copies the contents of r to c using the sendfile
// system call to minimize copies.
// if handled == true, sendFile returns the number (potentially zero) of bytes
// copied and any non-EOF error.
// if handled == false, sendFile performed no work.
function send_file(mutable c: &NetFD, mutable r: io::Reader) -> (int64, Error, boolean) {
    let mutable written: int64 = 0
    let mutable err: Error = nil
    let mutable handled: boolean = false
    if not supports_sendfile() {
        return (0, nil, false)
    }
    let mutable remain: int64 = 0
    let (mutable lr, mutable ok) = try_as<&io::LimitedReader>(r)
    if ok {
        (remain, r) = (lr.n, lr.r)
        if remain <= 0 {
            return (0, nil, true)
        }
    }
    let mutable f: syscall::Conn = nil
    (f, ok) = try_as<syscall::Conn>(r)
    if not ok {
        return (0, nil, false)
    }
    let mutable sc: syscall::RawConn = nil
    (sc, err) = f.syscall_conn()
    if err != nil {
        return (0, nil, false)
    }
    let mutable werr: Error = nil
    err = sc.read(function(fd: uintptr) -> boolean {
        (written, werr, handled) = poll::send_file(&c.pfd, fd, remain)
        return true
    })
    if err == nil {
        err = werr
    }
    if lr != nil {
        lr.n = remain - written
    }
    return (written, wrap_syscall_error("sendfile", err), handled)
}
