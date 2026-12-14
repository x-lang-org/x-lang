// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix

// Translated from go1.27.5 src/net/file_unix_test.go
module net

import internal.syscall.unix
import testing
import os
import syscall

// For backward compatibility, opening a net.Conn, turning it into an os.File,
// and calling the Fd method should return a blocking descriptor.
export function test_file_fd_blocks(mutable t: &testing::T) {
    if not testable_network("unix") {
        t.common.skipf("skipping: unix sockets not supported")
    }
    let mutable ls = new_local_server(t, "unix")
    defer ls.teardown()
    let errc = Channel<Error>::new(1)
    let done = Channel<boolean>::new()
    let handler = function(ls: &LocalServer, ln: Listener) {
        let (server, err) = ln.accept()
        errc.send(err)
        if err != nil {
            return
        }
        defer server.close()
        done.receive()
    }
    {
        let err = ls.buildup(handler)
        if err != nil {
            t.common.fatal(err)
        }
    }
    defer done.close()
    let (client, mutable err) = dial(ls.listener.addr().network(), ls.listener.addr().string())
    if err != nil {
        t.common.fatal(err)
    }
    defer client.close()
    {
        let err = errc.receive()
        if err != nil {
            t.common.fatalf("server error: %v", err)
        }
    }
    let mutable rawconn: syscall::RawConn = nil
    (rawconn, err) = (assert_as<&UnixConn>(client)).syscall_conn()
    if err != nil {
        t.common.fatal(err)
    }
    err = rawconn.control(function(fd: uintptr) {
        let (nonblock, err) = unix::is_nonblock(fd as integer)
        if err != nil {
            t.common.fatal(err)
        }
        if not nonblock {
            t.common.fatal("unix socket is in blocking mode")
        }
    })
    if err != nil {
        t.common.fatal(err)
    }
    let mutable file: &os::File = nil
    (file, err) = (assert_as<&UnixConn>(client)).conn.file()
    if err != nil {
        t.common.fatal(err)
    }
    (rawconn, err) = file.syscall_conn()
    if err != nil {
        t.common.fatal(err)
    }
    err = rawconn.control(function(fd: uintptr) {
        let (nonblock, err) = unix::is_nonblock(fd as integer)
        if err != nil {
            t.common.fatal(err)
        }
        if not nonblock {
            t.common.fatal("unix socket as os.File is in blocking mode")
        }
    })
    if err != nil {
        t.common.fatal(err)
    }
    let fd = file.fd()
    let mutable nonblock: boolean = false
    (nonblock, err) = unix::is_nonblock(fd as integer)
    if err != nil {
        t.common.fatal(err)
    }
    if nonblock {
        t.common.error("unix socket through os.File.Fd is non-blocking")
    }
}
