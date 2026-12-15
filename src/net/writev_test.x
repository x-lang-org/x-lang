// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/net/writev_test.x
module net

import bytes
import fmt
import internal.poll
import io
import reflect
import runtime
import sync
import testing

export function test_buffers_read(mutable t: &testing::T) {
    const STORY = "once upon a time in Gopherland ... "
    let mutable buffers = Buffers { "once " as [byte], "upon " as [byte], "a " as [byte], "time " as [byte], "in " as [byte], "Gopherland ... " as [byte] }
    let (got, err) = io::read_all(&buffers)
    if err != nil {
        t.fatal(err)
    }
    if got as string != STORY {
        t.errorf("read %q; want %q", got, STORY)
    }
    if buffers.length() != 0 {
        t.errorf("len(buffers) = %d; want 0", buffers.length())
    }
}

export function test_buffers_consume(mutable t: &testing::T) {
    let tests: [struct { in: Buffers, consume: int64, want: Buffers }] = [
        struct { in: Buffers, consume: int64, want: Buffers } { in: Buffers { "foo" as [byte], "bar" as [byte] }, consume: 0, want: Buffers { "foo" as [byte], "bar" as [byte] } },
        struct { in: Buffers, consume: int64, want: Buffers } { in: Buffers { "foo" as [byte], "bar" as [byte] }, consume: 2, want: Buffers { "o" as [byte], "bar" as [byte] } },
        struct { in: Buffers, consume: int64, want: Buffers } { in: Buffers { "foo" as [byte], "bar" as [byte] }, consume: 3, want: Buffers { "bar" as [byte] } },
        struct { in: Buffers, consume: int64, want: Buffers } { in: Buffers { "foo" as [byte], "bar" as [byte] }, consume: 4, want: Buffers { "ar" as [byte] } },
        struct { in: Buffers, consume: int64, want: Buffers } { in: Buffers { nil, nil, nil, "bar" as [byte] }, consume: 1, want: Buffers { "ar" as [byte] } },
        struct { in: Buffers, consume: int64, want: Buffers } { in: Buffers { nil, nil, nil, "foo" as [byte] }, consume: 0, want: Buffers { "foo" as [byte] } },
        struct { in: Buffers, consume: int64, want: Buffers } { in: Buffers { nil, nil, nil }, consume: 0, want: Buffers::with_length(0) }
    ]
    for (i, tt) in tests {
        let mutable in = tt.in
        in.consume(tt.consume)
        if not reflect::deep_equal(in, tt.want) {
            t.errorf("%d. after consume(%d) = %+v, want %+v", i, tt.consume, in, tt.want)
        }
    }
}

export function test_buffers_write_to(mutable t: &testing::T) {
    for name in (([string]) { "WriteTo", "Copy" }) {
        for size in (([integer]) { 0, 10, 1023, 1024, 1025 }) {
            t.run(fmt::sprintf("%s/%d", name, size), function(t: &testing::T) {
                test_buffer_write_to(t, size, name == "Copy")
            })
        }
    }
}

function test_buffer_write_to(mutable t: &testing::T, chunks: integer, use_copy: boolean) {
    let old_hook = poll::test_hook_did_writev
    defer function() {
        poll::test_hook_did_writev = old_hook
    }()
    let mutable write_log = struct { export mutex: sync::Mutex, log: [integer] } {}
    poll::test_hook_did_writev = function(size: integer) {
        write_log.mutex.lock()
        write_log.log = write_log.log.appending(size)
        write_log.mutex.unlock()
    }
    let mutable want = bytes::Buffer {}
    {
        let mutable i = 0
        while i < chunks {
            want.write_byte(i as byte)
            i += 1
        }
    }
    with_tcp_conn_pair(t, function(c: &TCPConn) -> Error {
        let mutable buffers = Buffers::with_length(chunks)
        for i in 0..<buffers.length() {
            buffers[i] = want.bytes()[i..<i + 1]
        }
        let mutable n: int64 = 0
        let mutable err: Error = nil
        if use_copy {
            (n, err) = io::copy(c, &buffers)
        } else {
            (n, err) = buffers.write_to(c)
        }
        if err != nil {
            return err
        }
        if buffers.length() != 0 {
            return fmt::errorf("len(buffers) = %d; want 0", buffers.length())
        }
        if n != want.len() as int64 {
            return fmt::errorf("Buffers.WriteTo returned %d; want %d", n, want.len())
        }
        return nil
    }, function(c: &TCPConn) -> Error {
        let (all, err) = io::read_all(c)
        if not bytes::equal(all, want.bytes()) or err != nil {
            return fmt::errorf("client read %q, %v; want %q, nil", all, err, want.bytes())
        }
        write_log.mutex.lock()
        let mutable got_sum: integer = 0
        for v in write_log.log {
            got_sum += v
        }
        let mutable want_sum: integer = 0
        when runtime::GOOS is {
            "aix" | "android" | "darwin" | "ios" | "dragonfly" | "freebsd" | "illumos" | "linux" | "netbsd" | "openbsd" | "solaris" => {
                let mutable want_min_calls: integer = 0
                want_sum = want.len()
                let mutable v = chunks
                while v > 0 {
                    want_min_calls += 1
                    v -= 1024
                }
                if write_log.log.length() < want_min_calls {
                    t.errorf("write calls = %v < wanted min %v", write_log.log.length(), want_min_calls)
                }
            }
            "windows" => {
                let mutable want_calls: integer = 0
                want_sum = want.len()
                if want_sum > 0 {
                    want_calls = 1
                }
                if write_log.log.length() != want_calls {
                    t.errorf("write calls = %v; want %v", write_log.log.length(), want_calls)
                }
            }
        }
        if got_sum != want_sum {
            t.errorf("writev call sum  = %v; want %v", got_sum, want_sum)
        }
        return nil
    })
}

export function test_writev_error(mutable t: &testing::T) {
    if runtime::GOOS == "windows" {
        t.skipf("skipping the test: windows does not have problem sending large chunks of data")
    }
    let ln = new_local_listener(t, "tcp")
    let ch = Channel<Conn>::new(1)
    defer function() {
        ln.close()
        for c in ch {
            c.close()
        }
    }()
    concurrently { function() {
        defer ch.close()
        let (c, err) = ln.accept()
        if err != nil {
            t.error(err)
            return
        }
        ch.send(c)
    }() }
    let (c1, err) = dial("tcp", ln.addr().string())
    if err != nil {
        t.fatal(err)
    }
    defer c1.close()
    let c2 = ch.receive()
    if c2 == nil {
        t.fatal("no server side connection")
    }
    c2.close()
    let buf = ([byte])::with_length(1 << 20)
    let mutable buffers = Buffers::with_length(1 << 10)
    for i in 0..<buffers.length() {
        buffers[i] = buf
    }
    {
        let (_, err) = buffers.write_to(c1)
        if err == nil {
            t.fatal("Buffers.WriteTo(closed conn) succeeded, want error")
        }
    }
}
