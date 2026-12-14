// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/writeto_linux_test.go
module os_test

import bytes
import internal.poll
import io
import net
import os as .
import strconv
import syscall
import testing
import unsafe as _

//go:linkname test_send_file os.TestSendFile
export function test_send_file(mutable t: &testing::T) {
    let sizes = [1, 42, 1025, syscall::getpagesize() + 1, 32769]
    t.run("sendfile-to-unix", function(mutable t: &testing::T) {
        for size in sizes {
            t.run(strconv::itoa(size), function(t: &testing::T) {
                test_send_file_inner(t, "unix", size as int64)
            })
        }
    })
    t.run("sendfile-to-tcp", function(mutable t: &testing::T) {
        for size in sizes {
            t.run(strconv::itoa(size), function(t: &testing::T) {
                test_send_file_inner(t, "tcp", size as int64)
            })
        }
    })
}

//go:linkname test_send_file_inner os.testSendFile
function test_send_file_inner(mutable t: &testing::T, proto: string, size: int64) {
    let (dst, mutable src, recv, data, hook) = new_send_file_test(t, proto, size)
    let (n, mutable err) = io::copy(dst, src)
    if err != nil {
        t.fatalf("io.Copy error: %v", err)
    }
    if n > 0 and not hook.called {
        t.fatal("expected to called poll.SendFile")
    }
    if hook.called and hook.srcfd != src.fd() as integer {
        t.fatalf("wrong source file descriptor: got %d, want %d", hook.srcfd, src.fd())
    }
    let (sc, ok) = try_as<syscall::Conn>(dst)
    if not ok {
        t.fatalf("destination is not a syscall.Conn")
    }
    let mutable rc: syscall::RawConn = nil
    (rc, err) = sc.syscall_conn()
    if err != nil {
        t.fatalf("destination SyscallConn error: %v", err)
    }
    {
        err = rc.control(function(fd: uintptr) {
            if hook.called and hook.dstfd != fd as integer {
                t.fatalf("wrong destination file descriptor: got %d, want %d", hook.dstfd, fd as integer)
            }
        })
        if err != nil {
            t.fatalf("destination Conn Control error: %v", err)
        }
    }
    let data_size = data.length()
    let dst_data = ([byte])::with_length(data_size)
    let mutable m: integer = 0
    (m, err) = io::read_full(recv, dst_data)
    if err != nil {
        t.fatalf("server Conn Read error: %v", err)
    }
    if n != data_size as int64 {
        t.fatalf("data length mismatch for io.Copy, got %d, want %d", n, data_size)
    }
    if m != data_size {
        t.fatalf("data length mismatch for net.Conn.Read, got %d, want %d", m, data_size)
    }
    if not bytes::equal(dst_data, data) {
        t.errorf("data mismatch, got %s, want %s", dst_data, data)
    }
}

//go:linkname new_send_file_test os.newSendFileTest
// new_send_file_test initializes a new test for sendfile.
// It creates source file and destination sockets, and populates the source file
// with random data of the specified size. It also hooks package os' call
// to poll.Sendfile and returns the hook so it can be inspected.
function new_send_file_test(mutable t: &testing::T, proto: string, size: int64) -> (net::Conn, &File, net::Conn, [byte], &SendFileHook) {
    t.helper()
    let hook = hook_send_file(t)
    let (client, server) = create_socket_pair(t, proto)
    let (temp_file, data) = create_temp_file(t, "writeto-sendfile-to-socket", size)
    return (client, temp_file, server, data, hook)
}

//go:linkname hook_send_file os.hookSendFile
function hook_send_file(mutable t: &testing::T) -> &SendFileHook {
    let mutable h = &SendFileHook {}
    let orig = poll::test_hook_did_send_file
    t.cleanup(function() {
        poll::test_hook_did_send_file = orig
    })
    poll::test_hook_did_send_file = function(dst_fd: &poll::FD, src: uintptr, written: int64, err: Error, handled: boolean) {
        h.called = true
        h.dstfd = dst_fd.sysfd
        h.srcfd = src as integer
        h.written = written
        h.err = err
        h.handled = handled
    }
    return h
}

struct SendFileHook {
    called: boolean,
    dstfd: integer,
    srcfd: integer,
    written: int64,
    handled: boolean,
    err: Error,
}
