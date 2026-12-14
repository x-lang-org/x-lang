// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/net/nettest/conntest.go
module nettest

import bytes
import encoding.binary
import io
import math.rand
import net
import runtime
import sync
import testing
import time

// MakePipe creates a connection between two endpoints and returns the pair
// as c1 and c2, such that anything written to c1 is read by c2 and vice-versa.
// The stop function closes all resources, including c1, c2, and the underlying
// net.Listener (if there is one), and should not be nil.
export type MakePipe = () -> (net::Conn, net::Conn, () -> unit, Error)

// test_conn tests that a net.Conn implementation properly satisfies the interface.
// The tests should not produce any false positives, but may experience
// false negatives. Thus, some issues may only be detected when the test is
// run multiple times. For maximal effectiveness, run the tests under the
// race detector.
export function test_conn(mutable t: &testing::T, mp: MakePipe) {
    t.run("BasicIO", function(t: &testing::T) {
        timeout_wrapper(t, mp, test_basic_io)
    })
    t.run("PingPong", function(t: &testing::T) {
        timeout_wrapper(t, mp, test_ping_pong)
    })
    t.run("RacyRead", function(t: &testing::T) {
        timeout_wrapper(t, mp, test_racy_read)
    })
    t.run("RacyWrite", function(t: &testing::T) {
        timeout_wrapper(t, mp, test_racy_write)
    })
    t.run("ReadTimeout", function(t: &testing::T) {
        timeout_wrapper(t, mp, test_read_timeout)
    })
    t.run("WriteTimeout", function(t: &testing::T) {
        timeout_wrapper(t, mp, test_write_timeout)
    })
    t.run("PastTimeout", function(t: &testing::T) {
        timeout_wrapper(t, mp, test_past_timeout)
    })
    t.run("PresentTimeout", function(t: &testing::T) {
        timeout_wrapper(t, mp, test_present_timeout)
    })
    t.run("FutureTimeout", function(t: &testing::T) {
        timeout_wrapper(t, mp, test_future_timeout)
    })
    t.run("CloseTimeout", function(t: &testing::T) {
        timeout_wrapper(t, mp, test_close_timeout)
    })
    t.run("ConcurrentMethods", function(t: &testing::T) {
        timeout_wrapper(t, mp, test_concurrent_methods)
    })
}

type ConnTester = (&testing::T, net::Conn, net::Conn) -> unit

function timeout_wrapper(mutable t: &testing::T, mp: MakePipe, f: ConnTester) {
    t.helper()
    let (c1, c2, stop, err) = mp()
    if err != nil {
        t.fatalf("unable to make pipe: %v", err)
    }
    let mutable once = sync::Once {}
    defer once.do(function() {
        stop()
    })
    let mutable timer = time::after_func(time::MINUTE, function() {
        once.do(function() {
            t.error("test timed out; terminating pipe")
            stop()
        })
    })
    defer timer.stop()
    f(t, c1, c2)
}

// test_basic_io tests that the data sent on c1 is properly received on c2.
function test_basic_io(mutable t: &testing::T, c1: net::Conn, c2: net::Conn) {
    let want = ([byte])::with_length(1 << 20)
    rand::new(rand::new_source(0)).read(want)
    let data_ch = Channel<[byte]>::new()
    concurrently { function() {
        let rd = bytes::new_reader(want)
        {
            let err = chunked_copy(c1, rd)
            if err != nil {
                t.errorf("unexpected c1.Write error: %v", err)
            }
        }
        {
            let err = c1.close()
            if err != nil {
                t.errorf("unexpected c1.Close error: %v", err)
            }
        }
    }() }
    concurrently { function() {
        let mutable wr = &bytes::Buffer {}
        {
            let err = chunked_copy(wr, c2)
            if err != nil {
                t.errorf("unexpected c2.Read error: %v", err)
            }
        }
        {
            let err = c2.close()
            if err != nil {
                t.errorf("unexpected c2.Close error: %v", err)
            }
        }
        data_ch.send(wr.bytes())
    }() }
    {
        let got = data_ch.receive()
        if not bytes::equal(got, want) {
            t.error("transmitted data differs")
        }
    }
}

// test_ping_pong tests that the two endpoints can synchronously send data to
// each other in a typical request-response pattern.
function test_ping_pong(mutable t: &testing::T, c1: net::Conn, c2: net::Conn) {
    let mutable wg = sync::WaitGroup {}
    defer wg.wait()
    let ping_ponger = function(c: net::Conn) {
        defer wg.done()
        let buf = ([byte])::with_length(8)
        let mutable prev: uint64 = 0
        loop {
            {
                let (_, err) = io::read_full(c, buf)
                if err != nil {
                    if err == io::eof {
                        break
                    }
                    t.errorf("unexpected Read error: %v", err)
                }
            }
            let v = binary::little_endian.uint64(buf)
            binary::little_endian.put_uint64(buf, v + 1)
            if prev != 0 and prev + 2 != v {
                t.errorf("mismatching value: got %d, want %d", v, prev + 2)
            }
            prev = v
            if v == 1000 {
                break
            }
            {
                let (_, err) = c.write(buf)
                if err != nil {
                    t.errorf("unexpected Write error: %v", err)
                    break
                }
            }
        }
        {
            let err = c.close()
            if err != nil {
                t.errorf("unexpected Close error: %v", err)
            }
        }
    }
    wg.add(2)
    concurrently { ping_ponger(c1) }
    concurrently { ping_ponger(c2) }
    {
        let (_, err) = c1.write(([byte])::with_length(8))
        if err != nil {
            t.errorf("unexpected c1.Write error: %v", err)
        }
    }
}

// test_racy_read tests that it is safe to mutate the input Read buffer
// immediately after cancellation has occurred.
function test_racy_read(t: &testing::T, c1: net::Conn, c2: net::Conn) {
    concurrently { chunked_copy(c2, rand::new(rand::new_source(0))) }
    let mutable wg = sync::WaitGroup {}
    defer wg.wait()
    c1.set_read_deadline(time::now().add(time::MILLISECOND))
    {
        let mutable i = 0
        while i < 10 {
            wg.add(1)
            concurrently { function() {
                defer wg.done()
                let b1 = ([byte])::with_length(1024)
                let b2 = ([byte])::with_length(1024)
                {
                    let mutable j = 0
                    while j < 100 {
                        let (_, err) = c1.read(b1)
                        b1.copy_from(b2)
                        if err != nil {
                            check_for_timeout_error(t, err)
                            c1.set_read_deadline(time::now().add(time::MILLISECOND))
                        }
                        j += 1
                    }
                }
            }() }
            i += 1
        }
    }
}

// test_racy_write tests that it is safe to mutate the input Write buffer
// immediately after cancellation has occurred.
function test_racy_write(t: &testing::T, c1: net::Conn, c2: net::Conn) {
    concurrently { chunked_copy(io::discard, c2) }
    let mutable wg = sync::WaitGroup {}
    defer wg.wait()
    c1.set_write_deadline(time::now().add(time::MILLISECOND))
    {
        let mutable i = 0
        while i < 10 {
            wg.add(1)
            concurrently { function() {
                defer wg.done()
                let b1 = ([byte])::with_length(1024)
                let b2 = ([byte])::with_length(1024)
                {
                    let mutable j = 0
                    while j < 100 {
                        let (_, err) = c1.write(b1)
                        b1.copy_from(b2)
                        if err != nil {
                            check_for_timeout_error(t, err)
                            c1.set_write_deadline(time::now().add(time::MILLISECOND))
                        }
                        j += 1
                    }
                }
            }() }
            i += 1
        }
    }
}

// test_read_timeout tests that Read timeouts do not affect Write.
function test_read_timeout(mutable t: &testing::T, c1: net::Conn, c2: net::Conn) {
    concurrently { chunked_copy(io::discard, c2) }
    c1.set_read_deadline(a_long_time_ago)
    let (_, err) = c1.read(([byte])::with_length(1024))
    check_for_timeout_error(t, err)
    {
        let (_, err) = c1.write(([byte])::with_length(1024))
        if err != nil {
            t.errorf("unexpected Write error: %v", err)
        }
    }
}

// test_write_timeout tests that Write timeouts do not affect Read.
function test_write_timeout(mutable t: &testing::T, c1: net::Conn, c2: net::Conn) {
    concurrently { chunked_copy(c2, rand::new(rand::new_source(0))) }
    c1.set_write_deadline(a_long_time_ago)
    let (_, err) = c1.write(([byte])::with_length(1024))
    check_for_timeout_error(t, err)
    {
        let (_, err) = c1.read(([byte])::with_length(1024))
        if err != nil {
            t.errorf("unexpected Read error: %v", err)
        }
    }
}

// test_past_timeout tests that a deadline set in the past immediately times out
// Read and Write requests.
function test_past_timeout(mutable t: &testing::T, c1: net::Conn, c2: net::Conn) {
    concurrently { chunked_copy(c2, c2) }
    test_roundtrip(t, c1)
    c1.set_deadline(a_long_time_ago)
    let (mutable n, mutable err) = c1.write(([byte])::with_length(1024))
    if n != 0 {
        t.errorf("unexpected Write count: got %d, want 0", n)
    }
    check_for_timeout_error(t, err)
    (n, err) = c1.read(([byte])::with_length(1024))
    if n != 0 {
        t.errorf("unexpected Read count: got %d, want 0", n)
    }
    check_for_timeout_error(t, err)
    test_roundtrip(t, c1)
}

// test_present_timeout tests that a past deadline set while there are pending
// Read and Write operations immediately times out those operations.
function test_present_timeout(mutable t: &testing::T, c1: net::Conn, c2: net::Conn) {
    let mutable wg = sync::WaitGroup {}
    defer wg.wait()
    wg.add(3)
    let deadline_set = Channel<boolean>::new(1)
    concurrently { function() {
        defer wg.done()
        time::sleep(100 * time::MILLISECOND)
        deadline_set.send(true)
        c1.set_read_deadline(a_long_time_ago)
        c1.set_write_deadline(a_long_time_ago)
    }() }
    concurrently { function() {
        defer wg.done()
        let (n, err) = c1.read(([byte])::with_length(1024))
        if n != 0 {
            t.errorf("unexpected Read count: got %d, want 0", n)
        }
        check_for_timeout_error(t, err)
        if deadline_set.length() == 0 {
            t.error("Read timed out before deadline is set")
        }
    }() }
    concurrently { function() {
        defer wg.done()
        let mutable err: Error = nil
        while err == nil {
            (_, err) = c1.write(([byte])::with_length(1024))
        }
        check_for_timeout_error(t, err)
        if deadline_set.length() == 0 {
            t.error("Write timed out before deadline is set")
        }
    }() }
}

// test_future_timeout tests that a future deadline will eventually time out
// Read and Write operations.
function test_future_timeout(t: &testing::T, c1: net::Conn, c2: net::Conn) {
    let mutable wg = sync::WaitGroup {}
    wg.add(2)
    c1.set_deadline(time::now().add(100 * time::MILLISECOND))
    concurrently { function() {
        defer wg.done()
        let (_, err) = c1.read(([byte])::with_length(1024))
        check_for_timeout_error(t, err)
    }() }
    concurrently { function() {
        defer wg.done()
        let mutable err: Error = nil
        while err == nil {
            (_, err) = c1.write(([byte])::with_length(1024))
        }
        check_for_timeout_error(t, err)
    }() }
    wg.wait()
    concurrently { chunked_copy(c2, c2) }
    resync_conn(t, c1)
    test_roundtrip(t, c1)
}

// test_close_timeout tests that calling Close immediately times out pending
// Read and Write operations.
function test_close_timeout(t: &testing::T, c1: net::Conn, c2: net::Conn) {
    concurrently { chunked_copy(c2, c2) }
    let mutable wg = sync::WaitGroup {}
    defer wg.wait()
    wg.add(3)
    c1.set_deadline(never_timeout)
    concurrently { function() {
        defer wg.done()
        time::sleep(100 * time::MILLISECOND)
        c1.close()
    }() }
    concurrently { function() {
        defer wg.done()
        let mutable err: Error = nil
        let buf = ([byte])::with_length(1024)
        while err == nil {
            (_, err) = c1.read(buf)
        }
    }() }
    concurrently { function() {
        defer wg.done()
        let mutable err: Error = nil
        let buf = ([byte])::with_length(1024)
        while err == nil {
            (_, err) = c1.write(buf)
        }
    }() }
}

// test_concurrent_methods tests that the methods of net.Conn can safely
// be called concurrently.
function test_concurrent_methods(mutable t: &testing::T, c1: net::Conn, c2: net::Conn) {
    if runtime::GOOS == "plan9" {
        t.skip("skipping on plan9; see https://golang.org/issue/20489")
    }
    concurrently { chunked_copy(c2, c2) }
    let mutable wg = sync::WaitGroup {}
    {
        let mutable i = 0
        while i < 100 {
            wg.add(7)
            concurrently { function() {
                defer wg.done()
                c1.read(([byte])::with_length(1024))
            }() }
            concurrently { function() {
                defer wg.done()
                c1.write(([byte])::with_length(1024))
            }() }
            concurrently { function() {
                defer wg.done()
                c1.set_deadline(time::now().add(10 * time::MILLISECOND))
            }() }
            concurrently { function() {
                defer wg.done()
                c1.set_read_deadline(a_long_time_ago)
            }() }
            concurrently { function() {
                defer wg.done()
                c1.set_write_deadline(a_long_time_ago)
            }() }
            concurrently { function() {
                defer wg.done()
                c1.local_addr()
            }() }
            concurrently { function() {
                defer wg.done()
                c1.remote_addr()
            }() }
            i += 1
        }
    }
    wg.wait()
    resync_conn(t, c1)
    test_roundtrip(t, c1)
}

// check_for_timeout_error checks that the error satisfies the Error interface
// and that Timeout returns true.
function check_for_timeout_error(mutable t: &testing::T, err: Error) {
    t.helper()
    {
        let (nerr, ok) = try_as<net::ErrorValue>(err)
        if ok {
            if not nerr.timeout() {
                if runtime::GOOS == "windows" and runtime::GOARCH == "arm64" and t.name() == "TestTestConn/TCP/RacyRead" {
                    t.logf("ignoring known failure mode on windows/arm64; see https://go.dev/issue/52893")
                } else {
                    t.errorf("got error: %v, want err.Timeout() = true", nerr)
                }
            }
        } else {
            t.errorf("got %T: %v, want net.Error", err, err)
        }
    }
}

// test_roundtrip writes something into c and reads it back.
// It assumes that everything written into c is echoed back to itself.
function test_roundtrip(mutable t: &testing::T, c: net::Conn) {
    t.helper()
    {
        let err = c.set_deadline(never_timeout)
        if err != nil {
            t.errorf("roundtrip SetDeadline error: %v", err)
        }
    }
    const S = "Hello, world!"
    let buf = S as [byte]
    {
        let (_, err) = c.write(buf)
        if err != nil {
            t.errorf("roundtrip Write error: %v", err)
        }
    }
    {
        let (_, err) = io::read_full(c, buf)
        if err != nil {
            t.errorf("roundtrip Read error: %v", err)
        }
    }
    if buf as string != S {
        t.errorf("roundtrip data mismatch: got %q, want %q", buf, S)
    }
}

// resync_conn resynchronizes the connection into a sane state.
// It assumes that everything written into c is echoed back to itself.
// It assumes that 0xff is not currently on the wire or in the read buffer.
function resync_conn(mutable t: &testing::T, c: net::Conn) {
    t.helper()
    c.set_deadline(never_timeout)
    let err_ch = Channel<Error>::new()
    concurrently { function() {
        let (_, err) = c.write([0xff])
        err_ch.send(err)
    }() }
    let buf = ([byte])::with_length(1024)
    loop {
        let (n, err) = c.read(buf)
        if n > 0 and bytes::index_byte(buf[..<n], 0xff) == n - 1 {
            break
        }
        if err != nil {
            t.errorf("unexpected Read error: %v", err)
            break
        }
    }
    {
        let err = err_ch.receive()
        if err != nil {
            t.errorf("unexpected Write error: %v", err)
        }
    }
}

// chunked_copy copies from r to w in fixed-width chunks to avoid
// causing a Write that exceeds the maximum packet size for packet-based
// connections like "unixpacket".
// We assume that the maximum packet size is at least 1024.
function chunked_copy(w: io::Writer, r: io::Reader) -> Error {
    let b = ([byte])::with_length(1024)
    let (_, err) = io::copy_buffer(Anon_conntest_0 { writer: w }, Anon_conntest_1 { reader: r }, b)
    return err
}

struct Anon_conntest_0 {
    export writer: io::Writer,
}

export function (self_recv: Anon_conntest_0).write(p: [byte]) -> (integer, Error) {
    return self_recv.writer.write(p)
}

struct Anon_conntest_1 {
    export reader: io::Reader,
}

export function (self_recv: Anon_conntest_1).read(p: [byte]) -> (integer, Error) {
    return self_recv.reader.read(p)
}
