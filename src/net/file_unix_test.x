// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build unix

// X 0.0.2 — src/net/file_unix_test.x
module net

import internal.syscall.unix
import testing

// For backward compatibility, opening a net.Conn, turning it into an os.File,
// and calling the Fd method should return a blocking descriptor.
export function test_file_fd_blocks(mutable t: &testing::T) {
    if not testable_network("unix") {
        t.skipf("skipping: unix sockets not supported")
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
            t.fatal(err)
        }
    }
    defer done.close()
    let (client, mutable err) = dial(ls.listener.addr().network(), ls.listener.addr().string())
    if err != nil {
        t.fatal(err)
    }
    defer client.close()
    {
        let err = errc.receive()
        if err != nil {
            t.fatalf("server error: %v", err)
        }
    }
    let (mutable rawconn, _re_0_1) = (assert_as<&UnixConn>(client)).syscall_conn()
    err = _re_0_1
    if err != nil {
        t.fatal(err)
    }
    err = rawconn.control(function(fd: uintptr) {
        let (nonblock, err) = unix::is_nonblock(fd as integer)
        if err != nil {
            t.fatal(err)
        }
        if not nonblock {
            t.fatal("unix socket is in blocking mode")
        }
    })
    if err != nil {
        t.fatal(err)
    }
    let (mutable file, _re_1_1) = (assert_as<&UnixConn>(client)).conn.file()
    err = _re_1_1
    if err != nil {
        t.fatal(err)
    }
    (rawconn, err) = file.syscall_conn()
    if err != nil {
        t.fatal(err)
    }
    err = rawconn.control(function(fd: uintptr) {
        let (nonblock, err) = unix::is_nonblock(fd as integer)
        if err != nil {
            t.fatal(err)
        }
        if not nonblock {
            t.fatal("unix socket as os.File is in blocking mode")
        }
    })
    if err != nil {
        t.fatal(err)
    }
    let fd = file.fd()
    let (nonblock, _re_2_1) = unix::is_nonblock(fd as integer)
    err = _re_2_1
    if err != nil {
        t.fatal(err)
    }
    if nonblock {
        t.error("unix socket through os.File.Fd is non-blocking")
    }
}
