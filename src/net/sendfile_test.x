// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/sendfile_test.go
module net

import bytes
import context
import crypto.sha256
import encoding.hex
import errors
import fmt
import internal.poll
import io
import math.rand
import os
import runtime
import strconv
import sync
import testing
import time

const NEWTON = "../testdata/Isaac.Newton-Opticks.txt"

const NEWTON_LEN = 567198

const NEWTON_SHA256 = "d4a9ac22462b35e7821a4f2706c211093da678620a8f9997989ee7cf8d507bbd"

function hook_supports_sendfile(mutable t: &testing::T) {
    if runtime::GOOS == "windows" {
        let orig_hook = test_hook_supports_sendfile
        test_hook_supports_sendfile = function() -> boolean {
            return true
        }
        t.common.cleanup(function() {
            test_hook_supports_sendfile = orig_hook
        })
    }
}

// expect_sendfile runs f, and verifies that internal/poll.SendFile successfully handles
// a write to wantConn during f's execution.
// On platforms where supportsSendfile() is false, expectSendfile runs f but does not
// expect a call to SendFile.
function expect_sendfile(mutable t: &testing::T, want_conn: Conn, f: () -> unit) {
    t.common.helper()
    hook_supports_sendfile(t)
    if not supports_sendfile() {
        f()
        return
    }
    let orig = poll::test_hook_did_send_file
    defer function() {
        poll::test_hook_did_send_file = orig
    }()
    let mutable called: boolean = false
    let mutable got_handled: boolean = false
    let mutable got_fd: &poll::FD = nil
    let mutable got_err: Error = nil
    poll::test_hook_did_send_file = function(dst_fd: &poll::FD, src: uintptr, written: int64, err: Error, handled: boolean) {
        if called {
            t.common.error("internal/poll.SendFile called multiple times, want one call")
        }
        called = true
        got_handled = handled
        got_fd = dst_fd
        got_err = err
    }
    f()
    if not called {
        t.common.error("internal/poll.SendFile was not called, want it to be")
        return
    }
    if not got_handled {
        t.common.error("internal/poll.SendFile did not handle the write, want it to, error:", got_err)
        return
    }
    if &(assert_as<&TCPConn>(want_conn)).conn.fd.pfd != got_fd {
        t.common.error("internal.poll.SendFile called with unexpected FD")
    }
}

export function test_sendfile(t: &testing::T) {
    test_sendfile_inner(t, NEWTON, NEWTON_SHA256, NEWTON_LEN, 0)
}

export function test_sendfile_with_exact_limit(t: &testing::T) {
    test_sendfile_inner(t, NEWTON, NEWTON_SHA256, NEWTON_LEN, NEWTON_LEN)
}

export function test_sendfile_with_limit_larger_than_file(t: &testing::T) {
    test_sendfile_inner(t, NEWTON, NEWTON_SHA256, NEWTON_LEN, NEWTON_LEN * 2)
}

export function test_sendfile_with_large_file(mutable t: &testing::T) {
    if runtime::GOARCH != "amd64" and runtime::GOARCH != "arm64" {
        t.common.skip("skipping on non-amd64 and non-arm64 platforms")
    }
    if testing::short() {
        t.common.skip("Skip it during short testing")
    }
    let mutable f = create_temp_file(t, 1 << 31)
    test_sendfile_inner(t, f.name(), "", 1 << 31, 0)
}

function test_sendfile_inner(mutable t: &testing::T, file_path: string, file_hash: string, size: int64, limit: int64) {
    let ln = new_local_listener(t, "tcp")
    defer ln.close()
    let errc = Channel<Error>::new(1)
    concurrently { function(ln: Listener) {
        let (conn, err) = ln.accept()
        if err != nil {
            errc.send(err)
            errc.close()
            return
        }
        concurrently { function() {
            defer errc.close()
            defer conn.close()
            let (mutable f, mutable err) = os::open(file_path)
            if err != nil {
                errc.send(err)
                return
            }
            defer f.close()
            let mutable sbytes: int64 = 0
            expect_sendfile(t, conn, function() {
                if limit > 0 {
                    (sbytes, err) = io::copy_n(conn, f, limit)
                    if err == io::eof and limit > size {
                        err = nil
                    }
                } else {
                    (sbytes, err) = io::copy(conn, f)
                }
            })
            if err != nil {
                errc.send(err)
                return
            }
            if sbytes != size {
                errc.send(fmt::errorf("sent %d bytes; expected %d", sbytes, size))
                return
            }
        }() }
    }(ln) }
    let (c, mutable err) = dial("tcp", ln.addr().string())
    if err != nil {
        t.common.fatal(err)
    }
    defer c.close()
    let h = sha256::new()
    let mutable rbytes: int64 = 0
    (rbytes, err) = io::copy(h, c)
    if err != nil {
        t.common.error(err)
    }
    if rbytes != size {
        t.common.errorf("received %d bytes; expected %d", rbytes, size)
    }
    if file_hash.length() > 0 and hex::encode_to_string(h.sum(nil)) != NEWTON_SHA256 {
        t.common.error("retrieved data hash did not match")
    }
    for err in errc {
        t.common.error(err)
    }
}

export function test_sendfile_parts(mutable t: &testing::T) {
    let ln = new_local_listener(t, "tcp")
    defer ln.close()
    let errc = Channel<Error>::new(1)
    concurrently { function(ln: Listener) {
        let (conn, err) = ln.accept()
        if err != nil {
            errc.send(err)
            errc.close()
            return
        }
        concurrently { function() {
            defer errc.close()
            defer conn.close()
            let (mutable f, mutable err) = os::open(NEWTON)
            if err != nil {
                errc.send(err)
                return
            }
            defer f.close()
            {
                let mutable i = 0
                while i < 3 {
                    expect_sendfile(t, conn, function() {
                        (_, err) = io::copy_n(conn, f, 3)
                    })
                    if err != nil {
                        errc.send(err)
                        return
                    }
                    i += 1
                }
            }
        }() }
    }(ln) }
    let (c, err) = dial("tcp", ln.addr().string())
    if err != nil {
        t.common.fatal(err)
    }
    defer c.close()
    let mutable buf = &bytes::Buffer {}
    buf.read_from(c)
    {
        let want = "Produced "
        let have = buf.string()
        if have != want {
            t.common.errorf("unexpected server reply %q, want %q", have, want)
        }
    }
    for err in errc {
        t.common.error(err)
    }
}

export function test_sendfile_seeked(mutable t: &testing::T) {
    let ln = new_local_listener(t, "tcp")
    defer ln.close()
    const SEEK_TO = 65 << 10
    const SEND_SIZE = 10 << 10
    let errc = Channel<Error>::new(1)
    concurrently { function(ln: Listener) {
        let (conn, err) = ln.accept()
        if err != nil {
            errc.send(err)
            errc.close()
            return
        }
        concurrently { function() {
            defer errc.close()
            defer conn.close()
            let (mutable f, mutable err) = os::open(NEWTON)
            if err != nil {
                errc.send(err)
                return
            }
            defer f.close()
            {
                let (_, err) = f.seek(SEEK_TO, io::SEEK_START)
                if err != nil {
                    errc.send(err)
                    return
                }
            }
            expect_sendfile(t, conn, function() {
                (_, err) = io::copy_n(conn, f, SEND_SIZE)
            })
            if err != nil {
                errc.send(err)
                return
            }
        }() }
    }(ln) }
    let (c, err) = dial("tcp", ln.addr().string())
    if err != nil {
        t.common.fatal(err)
    }
    defer c.close()
    let mutable buf = &bytes::Buffer {}
    buf.read_from(c)
    if buf.len() != SEND_SIZE {
        t.common.errorf("Got %d bytes; want %d", buf.len(), SEND_SIZE)
    }
    for err in errc {
        t.common.error(err)
    }
}

// Test that sendfile doesn't put a pipe into blocking mode.
export function test_sendfile_pipe(mutable t: &testing::T) {
    when runtime::GOOS is {
        "plan9" | "windows" | "js" | "wasip1" => {
            t.common.skipf("skipping on %s", runtime::GOOS)
        }
    }
    t.parallel()
    let ln = new_local_listener(t, "tcp")
    defer ln.close()
    let (mutable r, mutable w, mutable err) = os::pipe()
    if err != nil {
        t.common.fatal(err)
    }
    defer w.close()
    defer r.close()
    let copied = Channel<boolean>::new()
    let mutable wg = sync::WaitGroup {}
    wg.add(1)
    concurrently { function() {
        defer wg.done()
        let (conn, mutable err) = ln.accept()
        if err != nil {
            t.common.error(err)
            return
        }
        defer conn.close()
        (_, err) = io::copy_n(conn, r, 1)
        if err != nil {
            t.common.error(err)
            return
        }
        copied.close()
    }() }
    wg.add(1)
    concurrently { function() {
        defer wg.done()
        let (_, err) = w.write(['a'])
        if err != nil {
            t.common.error(err)
        }
    }() }
    wg.add(1)
    concurrently { function() {
        defer wg.done()
        let (conn, err) = dial("tcp", ln.addr().string())
        if err != nil {
            t.common.error(err)
            return
        }
        defer conn.close()
        io::copy(io::discard, conn)
    }() }
    copied.receive()
    {
        let err = r.set_deadline(time::now().add(time::MICROSECOND))
        if err != nil {
            t.common.fatal(err)
        }
    }
    wg.add(1)
    concurrently { function() {
        defer wg.done()
        time::sleep(50 * time::MILLISECOND)
        w.write(['b'])
    }() }
    (_, err) = r.read(([byte])::with_length(1))
    if err == nil {
        t.common.error("Read did not time out")
    } else if not os::is_timeout(err) {
        t.common.errorf("got error %v, expected a time out", err)
    }
    wg.wait()
}

// Issue 43822: tests that returns EOF when conn write timeout.
export function test_sendfile_on_write_timeout_exceeded(mutable t: &testing::T) {
    let ln = new_local_listener(t, "tcp")
    defer ln.close()
    let errc = Channel<Error>::new(1)
    concurrently { function(ln: Listener) -> Error {
        let ret_err: Error = nil
        defer function() {
            errc.send(ret_err)
            errc.close()
        }()
        let (conn, mutable err) = ln.accept()
        if err != nil {
            return err
        }
        defer conn.close()
        {
            let err = conn.set_write_deadline(time::now().add(-1 * time::HOUR))
            if err != nil {
                return err
            }
        }
        let mutable f: &os::File = nil
        (f, err) = os::open(NEWTON)
        if err != nil {
            return err
        }
        defer f.close()
        (_, err) = io::copy(conn, f)
        if errors::is(err, os::err_deadline_exceeded) {
            return nil
        }
        if err == nil {
            err = fmt::errorf("expected ErrDeadlineExceeded, but got nil")
        }
        return err
    }(ln) }
    let (conn, mutable err) = dial("tcp", ln.addr().string())
    if err != nil {
        t.common.fatal(err)
    }
    defer conn.close()
    let mutable n: int64 = 0
    (n, err) = io::copy(io::discard, conn)
    if err != nil {
        t.common.fatalf("expected nil error, but got %v", err)
    }
    if n != 0 {
        t.common.fatalf("expected receive zero, but got %d byte(s)", n)
    }
    {
        let err = errc.receive()
        if err != nil {
            t.common.fatal(err)
        }
    }
}

export function benchmark_sendfile_zero_bytes(mutable b: &testing::B) {
    let mutable wg = sync::WaitGroup {}
    let (ctx, cancel) = context::with_cancel(context::background())
    defer wg.wait()
    let ln = new_local_listener(b, "tcp")
    defer ln.close()
    let (mutable temp_file, mutable err) = os::create_temp(b.common.temp_dir(), "test.txt")
    if err != nil {
        b.common.fatalf("failed to create temp file: %v", err)
    }
    defer temp_file.close()
    let file_name = temp_file.name()
    let data_size = b.n
    wg.add(1)
    concurrently { function(mutable f: &os::File) {
        defer wg.done()
        {
            let mutable i = 0
            while i < data_size {
                {
                    let (_, err) = f.write([1])
                    if err != nil {
                        b.common.errorf("failed to write: %v", err)
                        return
                    }
                }
                if i % 1000 == 0 {
                    f.sync()
                }
                i += 1
            }
        }
    }(temp_file) }
    b.reset_timer()
    b.report_allocs()
    wg.add(1)
    concurrently { function(ln: Listener, file_name: string) {
        defer wg.done()
        let (conn, mutable err) = ln.accept()
        if err != nil {
            b.common.errorf("failed to accept: %v", err)
            return
        }
        defer conn.close()
        let mutable f: &os::File = nil
        (f, err) = os::open_file(file_name, os::O_RDONLY, 0o660)
        if err != nil {
            b.common.errorf("failed to open file: %v", err)
            return
        }
        defer f.close()
        loop {
            if ctx.err() != nil {
                return
            }
            {
                let (_, err) = io::copy(conn, f)
                if err != nil {
                    b.common.errorf("failed to copy: %v", err)
                    return
                }
            }
        }
    }(ln, file_name) }
    let mutable conn: Conn = nil
    (conn, err) = dial("tcp", ln.addr().string())
    if err != nil {
        b.common.fatalf("failed to dial: %v", err)
    }
    defer conn.close()
    let mutable n: int64 = 0
    (n, err) = io::copy_n(io::discard, conn, data_size as int64)
    if err != nil {
        b.common.fatalf("failed to copy: %v", err)
    }
    if n != data_size as int64 {
        b.common.fatalf("expected %d copied bytes, but got %d", data_size, n)
    }
    cancel()
}

export function benchmark_send_file(mutable b: &testing::B) {
    if runtime::GOOS == "windows" {
        b.common.skipf("skipping on %s", runtime::GOOS)
    }
    b.run("file-to-tcp", function(b: &testing::B) {
        benchmark_send_file_inner(b, "tcp")
    })
    b.run("file-to-unix", function(b: &testing::B) {
        benchmark_send_file_inner(b, "unix")
    })
}

function benchmark_send_file_inner(mutable b: &testing::B, proto: string) {
    {
        let mutable i = 0
        while i <= 10 {
            let size = 1 << (i + 10)
            let bench = SendFileBench { proto: proto, chunk_size: size }
            b.run(strconv::itoa(size), bench.bench_send_file)
            i += 1
        }
    }
}

struct SendFileBench {
    proto: string,
    chunk_size: integer,
}

function (bench: SendFileBench).bench_send_file(mutable b: &testing::B) {
    let file_size = b.n * bench.chunk_size
    let f = create_temp_file(b, file_size as int64)
    let (client, server) = spawn_test_socket_pair(b, bench.proto)
    defer server.close()
    let (clean_up, mutable err) = start_test_socket_peer(b, client, "r", bench.chunk_size, file_size)
    if err != nil {
        client.close()
        b.common.fatal(err)
    }
    defer clean_up(b)
    b.report_allocs()
    b.set_bytes(bench.chunk_size as int64)
    b.reset_timer()
    let mutable sent: int64 = 0
    (sent, err) = io::copy(server, f)
    if err != nil {
        b.common.fatalf("failed to copy data with sendfile, error: %v", err)
    }
    if sent != file_size as int64 {
        b.common.fatalf("bytes sent mismatch, got: %d, want: %d", sent, file_size)
    }
}

function create_temp_file(tb: testing::TB, size: int64) -> &os::File {
    let (mutable f, err) = os::create_temp(tb.temp_dir(), "sendfile-bench")
    if err != nil {
        tb.fatalf("failed to create temporary file: %v", err)
    }
    tb.cleanup(function() {
        f.close()
    })
    {
        let (_, err) = io::copy_n(f, new_rand_reader(tb), size)
        if err != nil {
            tb.fatalf("failed to fill the file with random data: %v", err)
        }
    }
    {
        let (_, err) = f.seek(0, io::SEEK_START)
        if err != nil {
            tb.fatalf("failed to rewind the file: %v", err)
        }
    }
    return f
}

function new_rand_reader(tb: testing::TB) -> io::Reader {
    let seed = time::now().unix_nano()
    tb.logf("Deterministic RNG seed based on timestamp: 0x%x", seed)
    return rand::new(rand::new_source(seed))
}
