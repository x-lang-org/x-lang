// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build linux

// Translated from go1.27.5 src/net/splice_linux_test.go
module net

import internal.poll
import io
import os
import strconv
import sync
import syscall
import testing

export function test_splice(mutable t: &testing::T) {
    t.run("tcp-to-tcp", function(t: &testing::T) {
        test_splice_inner(t, "tcp", "tcp")
    })
    if not testable_network("unixgram") {
        t.common.skip("skipping unix-to-tcp tests")
    }
    t.run("unix-to-tcp", function(t: &testing::T) {
        test_splice_inner(t, "unix", "tcp")
    })
    t.run("tcp-to-unix", function(t: &testing::T) {
        test_splice_inner(t, "tcp", "unix")
    })
    t.run("tcp-to-file", function(t: &testing::T) {
        test_splice_to_file(t, "tcp", "file")
    })
    t.run("unix-to-file", function(t: &testing::T) {
        test_splice_to_file(t, "unix", "file")
    })
    t.run("no-unixpacket", test_splice_no_unixpacket)
    t.run("no-unixgram", test_splice_no_unixgram)
}

function test_splice_to_file(mutable t: &testing::T, up_net: string, down_net: string) {
    t.run("simple", SpliceTestCase { up_net: up_net, down_net: down_net, chunk_size: 128, total_size: 128, limit_read_size: 0 }.test_file)
    t.run("multipleWrite", SpliceTestCase { up_net: up_net, down_net: down_net, chunk_size: 4096, total_size: 1 << 20, limit_read_size: 0 }.test_file)
    t.run("big", SpliceTestCase { up_net: up_net, down_net: down_net, chunk_size: 5 << 20, total_size: 1 << 30, limit_read_size: 0 }.test_file)
    t.run("honorsLimitedReader", SpliceTestCase { up_net: up_net, down_net: down_net, chunk_size: 4096, total_size: 1 << 20, limit_read_size: 1 << 10 }.test_file)
    t.run("updatesLimitedReaderN", SpliceTestCase { up_net: up_net, down_net: down_net, chunk_size: 1024, total_size: 4096, limit_read_size: 4096 + 100 }.test_file)
    t.run("limitedReaderAtLimit", SpliceTestCase { up_net: up_net, down_net: down_net, chunk_size: 32, total_size: 128, limit_read_size: 128 }.test_file)
}

function test_splice_inner(mutable t: &testing::T, up_net: string, down_net: string) {
    t.run("simple", SpliceTestCase { up_net: up_net, down_net: down_net, chunk_size: 128, total_size: 128, limit_read_size: 0 }.test)
    t.run("multipleWrite", SpliceTestCase { up_net: up_net, down_net: down_net, chunk_size: 4096, total_size: 1 << 20, limit_read_size: 0 }.test)
    t.run("big", SpliceTestCase { up_net: up_net, down_net: down_net, chunk_size: 5 << 20, total_size: 1 << 30, limit_read_size: 0 }.test)
    t.run("honorsLimitedReader", SpliceTestCase { up_net: up_net, down_net: down_net, chunk_size: 4096, total_size: 1 << 20, limit_read_size: 1 << 10 }.test)
    t.run("updatesLimitedReaderN", SpliceTestCase { up_net: up_net, down_net: down_net, chunk_size: 1024, total_size: 4096, limit_read_size: 4096 + 100 }.test)
    t.run("limitedReaderAtLimit", SpliceTestCase { up_net: up_net, down_net: down_net, chunk_size: 32, total_size: 128, limit_read_size: 128 }.test)
    t.run("readerAtEOF", function(t: &testing::T) {
        test_splice_reader_at_eof(t, up_net, down_net)
    })
    t.run("issue25985", function(t: &testing::T) {
        test_splice_issue25985(t, up_net, down_net)
    })
}

struct SpliceTestCase {
    up_net: string,
    down_net: string,
    chunk_size: integer,
    total_size: integer,
    limit_read_size: integer,
}

function (tc: SpliceTestCase).test(mutable t: &testing::T) {
    let hook = hook_splice(t)
    let mutable size = tc.total_size
    if tc.limit_read_size > 0 {
        if tc.limit_read_size < size {
            size = tc.limit_read_size
        }
    }
    let (client_up, server_up) = spawn_test_socket_pair(t, tc.up_net)
    defer server_up.close()
    let (mutable cleanup, mutable err) = start_test_socket_peer(t, client_up, "w", tc.chunk_size, size)
    if err != nil {
        t.common.fatal(err)
    }
    defer cleanup(t)
    let (client_down, server_down) = spawn_test_socket_pair(t, tc.down_net)
    defer server_down.close()
    (cleanup, err) = start_test_socket_peer(t, client_down, "r", tc.chunk_size, size)
    if err != nil {
        t.common.fatal(err)
    }
    defer cleanup(t)
    let mutable r: io::Reader = server_up
    if tc.limit_read_size > 0 {
        r = &io::LimitedReader { n: tc.limit_read_size as int64, r: server_up }
        defer server_up.close()
    }
    let mutable n: int64 = 0
    (n, err) = io::copy(server_down, r)
    if err != nil {
        t.common.fatal(err)
    }
    {
        let want = size as int64
        if want != n {
            t.common.errorf("want %d bytes spliced, got %d", want, n)
        }
    }
    if tc.limit_read_size > 0 {
        let mutable want_n = 0
        if tc.limit_read_size > size {
            want_n = tc.limit_read_size - size
        }
        {
            let n = (assert_as<&io::LimitedReader>(r)).n
            if n != want_n as int64 {
                t.common.errorf("r.N = %d, want %d", n, want_n)
            }
        }
    }
    if tc.limit_read_size == 0 or tc.down_net == "tcp" {
        if n > 0 and not hook.called {
            t.common.fatal("expected poll.Splice to be called")
        }
        verify_splice_fds(t, server_down, hook, "dst")
        verify_splice_fds(t, server_up, hook, "src")
        if not hook.handled or hook.written != size as int64 or hook.err != nil {
            t.common.errorf("expected handled = true, written = %d, err = nil, but got handled = %t, written = %d, err = %v", size, hook.handled, hook.written, hook.err)
        }
    } else if hook.called {
        t.common.errorf("expected poll.Splice not be called")
    }
}

function verify_splice_fds(mutable t: &testing::T, c: Conn, hook: &SpliceHook, fd_type: string) {
    t.common.helper()
    let (sc, ok) = try_as<syscall::Conn>(c)
    if not ok {
        t.common.fatalf("expected syscall.Conn")
    }
    let (rc, err) = sc.syscall_conn()
    if err != nil {
        t.common.fatalf("syscall.Conn.SyscallConn error: %v", err)
    }
    let mutable hook_fd: integer = 0
    when fd_type is {
        "src" => {
            hook_fd = hook.srcfd
        }
        "dst" => {
            hook_fd = hook.dstfd
        }
        _ => {
            t.common.fatalf("unknown fdType %q", fd_type)
        }
    }
    {
        let err = rc.control(function(fd: uintptr) {
            if hook.called and hook_fd != fd as integer {
                t.common.fatalf("wrong %s file descriptor: got %d, want %d", fd_type, hook.dstfd, fd as integer)
            }
        })
        if err != nil {
            t.common.fatalf("syscall.RawConn.Control error: %v", err)
        }
    }
}

function (tc: SpliceTestCase).test_file(mutable t: &testing::T) {
    let hook = hook_splice(t)
    let mutable actual_size = tc.total_size
    if tc.limit_read_size > 0 {
        if tc.limit_read_size < actual_size {
            actual_size = tc.limit_read_size
        }
    }
    let (mutable f, mutable err) = os::open_file(os::DEV_NULL, os::O_WRONLY, 0)
    if err != nil {
        t.common.fatal(err)
    }
    defer f.close()
    let (client, server) = spawn_test_socket_pair(t, tc.up_net)
    defer server.close()
    let mutable cleanup: (testing::TB) -> unit = nil
    (cleanup, err) = start_test_socket_peer(t, client, "w", tc.chunk_size, actual_size)
    if err != nil {
        client.close()
        t.common.fatal("failed to start splice client:", err)
    }
    defer cleanup(t)
    let mutable r: io::Reader = server
    if tc.limit_read_size > 0 {
        r = &io::LimitedReader { n: tc.limit_read_size as int64, r: r }
    }
    let mutable got: int64 = 0
    (got, err) = io::copy(f, r)
    if err != nil {
        t.common.fatalf("failed to ReadFrom with error: %v", err)
    }
    if got > 0 and hook.called {
        t.common.error("expected not poll.Splice to be called")
    }
    {
        let want = actual_size as int64
        if got != want {
            t.common.errorf("got %d bytes, want %d", got, want)
        }
    }
    if tc.limit_read_size > 0 {
        let mutable want_n = 0
        if tc.limit_read_size > actual_size {
            want_n = tc.limit_read_size - actual_size
        }
        {
            let got_n = (assert_as<&io::LimitedReader>(r)).n
            if got_n != want_n as int64 {
                t.common.errorf("r.N = %d, want %d", got_n, want_n)
            }
        }
    }
}

function test_splice_reader_at_eof(mutable t: &testing::T, up_net: string, down_net: string) {
    if down_net == "unix" {
        t.common.skip("skipping test on unix socket")
    }
    let hook = hook_splice(t)
    let (client_up, server_up) = spawn_test_socket_pair(t, up_net)
    defer client_up.close()
    let (client_down, server_down) = spawn_test_socket_pair(t, down_net)
    defer client_down.close()
    defer server_down.close()
    server_up.close()
    let msg = "bye"
    concurrently { function() {
        (assert_as<io::ReaderFrom>(server_down)).read_from(server_up)
        io::write_string(server_down, msg)
    }() }
    let buf = ([byte])::with_length(3)
    let (n, err) = io::read_full(client_down, buf)
    if err != nil {
        t.common.errorf("clientDown: %v", err)
    }
    if buf as string != msg {
        t.common.errorf("clientDown got %q, want %q", buf, msg)
    }
    if n > 0 and not hook.called {
        t.common.fatal("expected poll.Splice to be called")
    }
    verify_splice_fds(t, server_down, hook, "dst")
    if not hook.handled or hook.written > 0 or hook.err == nil {
        t.common.errorf("expected handled = true, written = 0, err != nil, but got handled = %t, written = %d, err = %v", hook.handled, hook.written, hook.err)
    }
}

function test_splice_issue25985(mutable t: &testing::T, up_net: string, down_net: string) {
    let front = new_local_listener(t, up_net)
    defer front.close()
    let back = new_local_listener(t, down_net)
    defer back.close()
    let mutable wg = sync::WaitGroup {}
    wg.add(2)
    let proxy = function() {
        let (src, mutable err) = front.accept()
        if err != nil {
            return
        }
        let mutable dst: Conn = nil
        (dst, err) = dial(down_net, back.addr().string())
        if err != nil {
            return
        }
        defer dst.close()
        defer src.close()
        concurrently { function() {
            io::copy(src, dst)
            wg.done()
        }() }
        concurrently { function() {
            io::copy(dst, src)
            wg.done()
        }() }
    }
    concurrently { proxy() }
    let (to_front, mutable err) = dial(up_net, front.addr().string())
    if err != nil {
        t.common.fatal(err)
    }
    io::write_string(to_front, "foo")
    to_front.close()
    let mutable from_proxy: Conn = nil
    (from_proxy, err) = back.accept()
    if err != nil {
        t.common.fatal(err)
    }
    defer from_proxy.close()
    (_, err) = io::read_all(from_proxy)
    if err != nil {
        t.common.fatal(err)
    }
    wg.wait()
}

function test_splice_no_unixpacket(mutable t: &testing::T) {
    let (client_up, server_up) = spawn_test_socket_pair(t, "unixpacket")
    defer client_up.close()
    defer server_up.close()
    let (client_down, server_down) = spawn_test_socket_pair(t, "tcp")
    defer client_down.close()
    defer server_down.close()
    let (_, err, handled) = splice_from((assert_as<&TCPConn>(server_down)).conn.fd, server_up)
    if err != nil or handled != false {
        t.common.fatalf("got err = %v, handled = %t, want nil error, handled == false", err, handled)
    }
}

function test_splice_no_unixgram(mutable t: &testing::T) {
    let (addr, mutable err) = resolve_unix_addr("unixgram", test_unix_addr(t))
    if err != nil {
        t.common.fatal(err)
    }
    defer os::remove(addr.name)
    let mutable up: &UnixConn = nil
    (up, err) = listen_unixgram("unixgram", addr)
    if err != nil {
        t.common.fatal(err)
    }
    defer up.conn.close()
    let (client_down, server_down) = spawn_test_socket_pair(t, "tcp")
    defer client_down.close()
    defer server_down.close()
    let mutable handled: boolean = false
    (_, err, handled) = splice_from((assert_as<&TCPConn>(server_down)).conn.fd, up)
    if err != nil or handled != false {
        t.common.fatalf("got err = %v, handled = %t, want nil error, handled == false", err, handled)
    }
}

export function benchmark_splice(mutable b: &testing::B) {
    test_hook_uninstaller.do(uninstall_test_hooks)
    b.run("tcp-to-tcp", function(b: &testing::B) {
        bench_splice(b, "tcp", "tcp")
    })
    b.run("unix-to-tcp", function(b: &testing::B) {
        bench_splice(b, "unix", "tcp")
    })
    b.run("tcp-to-unix", function(b: &testing::B) {
        bench_splice(b, "tcp", "unix")
    })
}

function bench_splice(mutable b: &testing::B, up_net: string, down_net: string) {
    {
        let mutable i = 0
        while i <= 10 {
            let chunk_size = 1 << ((i + 10) as uint)
            let tc = SpliceTestCase { up_net: up_net, down_net: down_net, chunk_size: chunk_size }
            b.run(strconv::itoa(chunk_size), tc.bench)
            i += 1
        }
    }
}

function (tc: SpliceTestCase).bench(mutable b: &testing::B) {
    let use_splice = true
    let (client_up, server_up) = spawn_test_socket_pair(b, tc.up_net)
    defer server_up.close()
    let (mutable cleanup, mutable err) = start_test_socket_peer(b, client_up, "w", tc.chunk_size, tc.chunk_size * b.n)
    if err != nil {
        b.common.fatal(err)
    }
    defer cleanup(b)
    let (client_down, server_down) = spawn_test_socket_pair(b, tc.down_net)
    defer server_down.close()
    (cleanup, err) = start_test_socket_peer(b, client_down, "r", tc.chunk_size, tc.chunk_size * b.n)
    if err != nil {
        b.common.fatal(err)
    }
    defer cleanup(b)
    b.set_bytes(tc.chunk_size as int64)
    b.reset_timer()
    if use_splice {
        let (_, err) = io::copy(server_down, server_up)
        if err != nil {
            b.common.fatal(err)
        }
    } else {
        struct OnlyReader {
            export reader: io::Reader,
        }
        let (_, err) = io::copy(server_down, OnlyReader { reader: server_up })
        if err != nil {
            b.common.fatal(err)
        }
    }
}

export function benchmark_splice_file(mutable b: &testing::B) {
    b.run("tcp-to-file", function(b: &testing::B) {
        benchmark_splice_file_inner(b, "tcp")
    })
    b.run("unix-to-file", function(b: &testing::B) {
        benchmark_splice_file_inner(b, "unix")
    })
}

function benchmark_splice_file_inner(mutable b: &testing::B, proto: string) {
    {
        let mutable i = 0
        while i <= 10 {
            let size = 1 << (i + 10)
            let bench = SpliceFileBench { proto: proto, chunk_size: size }
            b.run(strconv::itoa(size), bench.bench_splice_file)
            i += 1
        }
    }
}

struct SpliceFileBench {
    proto: string,
    chunk_size: integer,
}

function (bench: SpliceFileBench).bench_splice_file(mutable b: &testing::B) {
    let (mutable f, mutable err) = os::open_file(os::DEV_NULL, os::O_WRONLY, 0)
    if err != nil {
        b.common.fatal(err)
    }
    defer f.close()
    let total_size = b.n * bench.chunk_size
    let (client, server) = spawn_test_socket_pair(b, bench.proto)
    defer server.close()
    let mutable cleanup: (testing::TB) -> unit = nil
    (cleanup, err) = start_test_socket_peer(b, client, "w", bench.chunk_size, total_size)
    if err != nil {
        client.close()
        b.common.fatalf("failed to start splice client: %v", err)
    }
    defer cleanup(b)
    b.report_allocs()
    b.set_bytes(bench.chunk_size as int64)
    b.reset_timer()
    let mutable got: int64 = 0
    (got, err) = io::copy(f, server)
    if err != nil {
        b.common.fatalf("failed to ReadFrom with error: %v", err)
    }
    {
        let want = total_size as int64
        if got != want {
            b.common.errorf("bytes sent mismatch, got: %d, want: %d", got, want)
        }
    }
}

function hook_splice(mutable t: &testing::T) -> &SpliceHook {
    t.common.helper()
    let mutable h = &SpliceHook {}
    h.install()
    t.common.cleanup(h.uninstall)
    return h
}

struct SpliceHook {
    called: boolean,
    dstfd: integer,
    srcfd: integer,
    remain: int64,
    written: int64,
    handled: boolean,
    err: Error,
    original: (&poll::FD, &poll::FD, int64) -> (int64, boolean, Error),
}

function (mutable h: &SpliceHook).install() {
    h.original = poll_splice
    poll_splice = function(dst: &poll::FD, src: &poll::FD, remain: int64) -> (int64, boolean, Error) {
        h.called = true
        h.dstfd = dst.sysfd
        h.srcfd = src.sysfd
        h.remain = remain
        (h.written, h.handled, h.err) = h.original(dst, src, remain)
        return (h.written, h.handled, h.err)
    }
}

function (h: &SpliceHook).uninstall() {
    poll_splice = h.original
}
