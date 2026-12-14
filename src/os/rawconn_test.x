// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test use of raw connections.
//
//go:build !plan9 && !js && !wasip1

// Translated from go1.27.5 src/os/rawconn_test.go
module os_test

import os
import syscall
import testing

export function test_raw_conn_read_write(mutable t: &testing::T) {
    t.parallel()
    let (mutable r, mutable w, mutable err) = os::pipe()
    if err != nil {
        t.common.fatal(err)
    }
    defer r.close()
    defer w.close()
    let mutable rconn: syscall::RawConn = nil
    (rconn, err) = r.syscall_conn()
    if err != nil {
        t.common.fatal(err)
    }
    let mutable wconn: syscall::RawConn = nil
    (wconn, err) = w.syscall_conn()
    if err != nil {
        t.common.fatal(err)
    }
    let mutable operr: Error = nil
    err = wconn.write(function(s: uintptr) -> boolean {
        (_, operr) = syscall::write(s as SyscallDescriptor, ['b'])
        return operr != syscall::EAGAIN
    })
    if err != nil {
        t.common.fatal(err)
    }
    if operr != nil {
        t.common.fatal(err)
    }
    let mutable n: integer = 0
    let buf = ([byte])::with_length(1)
    err = rconn.read(function(s: uintptr) -> boolean {
        (n, operr) = syscall::read(s as SyscallDescriptor, buf)
        return operr != syscall::EAGAIN
    })
    if err != nil {
        t.common.fatal(err)
    }
    if operr != nil {
        t.common.fatal(operr)
    }
    if n != 1 {
        t.common.errorf("read %d bytes, expected 1", n)
    }
    if buf[0] != 'b' {
        t.common.errorf("read %q, expected %q", buf, "b")
    }
}
