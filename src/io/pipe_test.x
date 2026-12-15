// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/io/pipe_test.x
module io_test

import bytes
import fmt
import io as .
import slices
import strings
import testing
import time

function check_write(mutable t: &testing::T, w: Writer, data: [byte], c: Channel<integer>) {
    let (n, err) = w.write(data)
    if err != nil {
        t.errorf("write: %v", err)
    }
    if n != data.length() {
        t.errorf("short write: %d != %d", n, data.length())
    }
    c.send(0)
}

// Test a single read/write pair.
export function test_pipe1(mutable t: &testing::T) {
    let c = Channel<integer>::new()
    let (mutable r, mutable w) = pipe()
    let buf = ([byte])::with_length(64)
    concurrently { check_write(t, w, "hello, world" as [byte], c) }
    let (n, err) = r.read(buf)
    if err != nil {
        t.errorf("read: %v", err)
    } else if n != 12 or buf[0..<12] as string != "hello, world" {
        t.errorf("bad read: got %q", buf[0..<n])
    }
    c.receive()
    r.close()
    w.close()
}

function reader(mutable t: &testing::T, r: Reader, c: Channel<integer>) {
    let buf = ([byte])::with_length(64)
    loop {
        let (n, err) = r.read(buf)
        if err == eof {
            c.send(0)
            break
        }
        if err != nil {
            t.errorf("read: %v", err)
        }
        c.send(n)
    }
}

// Test a sequence of read/write pairs.
export function test_pipe2(mutable t: &testing::T) {
    let c = Channel<integer>::new()
    let (r, mutable w) = pipe()
    concurrently { reader(t, r, c) }
    let buf = ([byte])::with_length(64)
    {
        let mutable i = 0
        while i < 5 {
            let p = buf[0..<5 + i * 10]
            let (n, err) = w.write(p)
            if n != p.length() {
                t.errorf("wrote %d, got %d", p.length(), n)
            }
            if err != nil {
                t.errorf("write: %v", err)
            }
            let nn = c.receive()
            if nn != n {
                t.errorf("wrote %d, read got %d", n, nn)
            }
            i += 1
        }
    }
    w.close()
    let nn = c.receive()
    if nn != 0 {
        t.errorf("final read got %d", nn)
    }
}

struct PipeReturn {
    n: integer,
    err: Error,
}

// Test a large write that requires multiple reads to satisfy.
function writer(w: WriteCloser, buf: [byte], c: Channel<PipeReturn>) {
    let (n, err) = w.write(buf)
    w.close()
    c.send(PipeReturn { n: n, err: err })
}

export function test_pipe3(mutable t: &testing::T) {
    let c = Channel<PipeReturn>::new()
    let (mutable r, w) = pipe()
    let mutable wdat = ([byte])::with_length(128)
    {
        let mutable i = 0
        while i < wdat.length() {
            wdat[i] = i as byte
            i += 1
        }
    }
    concurrently { writer(w, wdat, c) }
    let rdat = ([byte])::with_length(1024)
    let mutable tot = 0
    {
        let mutable n = 1
        while n <= 256 {
            let (nn, err) = r.read(rdat[tot..<tot + n])
            if err != nil and err != eof {
                t.fatalf("read: %v", err)
            }
            let mutable expect = n
            if n == 128 {
                expect = 1
            } else if n == 256 {
                expect = 0
                if err != eof {
                    t.fatalf("read at end: %v", err)
                }
            }
            if nn != expect {
                t.fatalf("read %d, expected %d, got %d", n, expect, nn)
            }
            tot += nn
            n *= 2
        }
    }
    let pr = c.receive()
    if pr.n != 128 or pr.err != nil {
        t.fatalf("write 128: %d, %v", pr.n, pr.err)
    }
    if tot != 128 {
        t.fatalf("total read %d != 128", tot)
    }
    {
        let mutable i = 0
        while i < 128 {
            if rdat[i] != i as byte {
                t.fatalf("rdat[%d] = %d", i, rdat[i])
            }
            i += 1
        }
    }
}

interface Closer_local {
    function close_with_error(_: Error) -> Error
    function close() -> Error
}

struct PipeTest {
    async: boolean,
    err: Error,
    close_with_error: boolean,
}

export function (p: PipeTest).string() -> string {
    return fmt::sprintf("async=%v err=%v closeWithError=%v", p.async, p.err, p.close_with_error)
}

let pipe_tests: [PipeTest] = [
    PipeTest { async: true, err: nil, close_with_error: false },
    PipeTest { async: true, err: nil, close_with_error: true },
    PipeTest { async: true, err: err_short_write, close_with_error: true },
    PipeTest { async: false, err: nil, close_with_error: false },
    PipeTest { async: false, err: nil, close_with_error: true },
    PipeTest { async: false, err: err_short_write, close_with_error: true }
]

function delay_close(mutable t: &testing::T, cl: Closer_local, ch: Channel<integer>, tt: PipeTest) {
    time::sleep(1 * time::MILLISECOND)
    let mutable err: Error = nil
    if tt.close_with_error {
        err = cl.close_with_error(tt.err)
    } else {
        err = cl.close()
    }
    if err != nil {
        t.errorf("delayClose: %v", err)
    }
    ch.send(0)
}

export function test_pipe_read_close(mutable t: &testing::T) {
    for tt in pipe_tests {
        let c = Channel<integer>::new(1)
        let (mutable r, w) = pipe()
        if tt.async {
            concurrently { delay_close(t, w, c, tt) }
        } else {
            delay_close(t, w, c, tt)
        }
        let buf = ([byte])::with_length(64)
        let (n, mutable err) = r.read(buf)
        c.receive()
        let mutable want = tt.err
        if want == nil {
            want = eof
        }
        if err != want {
            t.errorf("read from closed pipe: %v want %v", err, want)
        }
        if n != 0 {
            t.errorf("read on closed pipe returned %d", n)
        }
        {
            err = r.close()
            if err != nil {
                t.errorf("r.Close: %v", err)
            }
        }
    }
}

// Test close on Read side during Read.
export function test_pipe_read_close2(mutable t: &testing::T) {
    let c = Channel<integer>::new(1)
    let (mutable r, _) = pipe()
    concurrently { delay_close(t, r, c, PipeTest {}) }
    let (n, err) = r.read(([byte])::with_length(64))
    c.receive()
    if n != 0 or err != err_closed_pipe {
        t.errorf("read from closed pipe: %v, %v want %v, %v", n, err, 0, err_closed_pipe)
    }
}

export function test_pipe_write_close(mutable t: &testing::T) {
    for tt in pipe_tests {
        let c = Channel<integer>::new(1)
        let (r, mutable w) = pipe()
        if tt.async {
            concurrently { delay_close(t, r, c, tt) }
        } else {
            delay_close(t, r, c, tt)
        }
        let (n, mutable err) = write_string(w, "hello, world")
        c.receive()
        let mutable expect = tt.err
        if expect == nil {
            expect = err_closed_pipe
        }
        if err != expect {
            t.errorf("write on closed pipe: %v want %v", err, expect)
        }
        if n != 0 {
            t.errorf("write on closed pipe returned %d", n)
        }
        {
            err = w.close()
            if err != nil {
                t.errorf("w.Close: %v", err)
            }
        }
    }
}

// Test close on Write side during Write.
export function test_pipe_write_close2(mutable t: &testing::T) {
    let c = Channel<integer>::new(1)
    let (_, mutable w) = pipe()
    concurrently { delay_close(t, w, c, PipeTest {}) }
    let (n, err) = w.write(([byte])::with_length(64))
    c.receive()
    if n != 0 or err != err_closed_pipe {
        t.errorf("write to closed pipe: %v, %v want %v, %v", n, err, 0, err_closed_pipe)
    }
}

export function test_write_empty(t: &testing::T) {
    let (mutable r, mutable w) = pipe()
    concurrently { function() {
        w.write(([byte])::with_length(0))
        w.close()
    }() }
    let b: [byte; 2] = ([byte; 2])::zero()
    read_full(r, b[0..<2])
    r.close()
}

export function test_write_nil(t: &testing::T) {
    let (mutable r, mutable w) = pipe()
    concurrently { function() {
        w.write(nil)
        w.close()
    }() }
    let b: [byte; 2] = ([byte; 2])::zero()
    read_full(r, b[0..<2])
    r.close()
}

export function test_write_after_writer_close(mutable t: &testing::T) {
    let (mutable r, mutable w) = pipe()
    defer r.close()
    let done = Channel<boolean>::new()
    let mutable write_err: Error = nil
    concurrently { function() {
        let (_, err) = w.write("hello" as [byte])
        if err != nil {
            t.errorf("got error: %q; expected none", err)
        }
        w.close()
        (_, write_err) = w.write("world" as [byte])
        done.send(true)
    }() }
    let buf = ([byte])::with_length(100)
    let mutable result: string = ""
    let (n, err) = read_full(r, buf)
    if err != nil and err != err_unexpected_eof {
        t.fatalf("got: %q; want: %q", err, err_unexpected_eof)
    }
    result = buf[0..<n] as string
    done.receive()
    if result != "hello" {
        t.errorf("got: %q; want: %q", result, "hello")
    }
    if write_err != err_closed_pipe {
        t.errorf("got: %q; want: %q", write_err, err_closed_pipe)
    }
}

export function test_pipe_close_error(mutable t: &testing::T) {
    let (mutable r, mutable w) = pipe()
    r.close_with_error(TestError1_pipe_test_0 {})
    {
        let (_, err) = w.write(nil)
        if err != (TestError1_pipe_test_0 {}) {
            t.errorf("Write error: got %T, want testError1", err)
        }
    }
    r.close_with_error(TestError2_pipe_test_1 {})
    {
        let (_, err) = w.write(nil)
        if err != (TestError1_pipe_test_0 {}) {
            t.errorf("Write error: got %T, want testError1", err)
        }
    }
    (r, w) = pipe()
    w.close_with_error(TestError1_pipe_test_0 {})
    {
        let (_, err) = r.read(nil)
        if err != (TestError1_pipe_test_0 {}) {
            t.errorf("Read error: got %T, want testError1", err)
        }
    }
    w.close_with_error(TestError2_pipe_test_1 {})
    {
        let (_, err) = r.read(nil)
        if err != (TestError1_pipe_test_0 {}) {
            t.errorf("Read error: got %T, want testError1", err)
        }
    }
}

export function test_pipe_concurrent(mutable t: &testing::T) {
    const INPUT = "0123456789abcdef"
    const COUNT = 8
    const READ_SIZE = 2
    t.run("Write", function(mutable t: &testing::T) {
        let (mutable r, mutable w) = pipe()
        {
            let mutable i = 0
            while i < COUNT {
                concurrently { function() {
                    time::sleep(time::MILLISECOND)
                    {
                        let (n, err) = w.write(INPUT as [byte])
                        if n != INPUT.length() or err != nil {
                            t.errorf("Write() = (%d, %v); want (%d, nil)", n, err, INPUT.length())
                        }
                    }
                }() }
                i += 1
            }
        }
        let buf = ([byte])::with_length(COUNT * INPUT.length())
        {
            let mutable i = 0
            while i < buf.length() {
                {
                    let (n, err) = r.read(buf[i..<i + READ_SIZE])
                    if n != READ_SIZE or err != nil {
                        t.errorf("Read() = (%d, %v); want (%d, nil)", n, err, READ_SIZE)
                    }
                }
                i += READ_SIZE
            }
        }
        let got = buf as string
        let want = strings::repeat(INPUT, COUNT)
        if got != want {
            t.errorf("got: %q; want: %q", got, want)
        }
    })
    t.run("Read", function(mutable t: &testing::T) {
        let (mutable r, mutable w) = pipe()
        let c = Channel<[byte]>::new(COUNT * INPUT.length() / READ_SIZE)
        {
            let mutable i = 0
            while i < c.capacity() {
                concurrently { function() {
                    time::sleep(time::MILLISECOND)
                    let buf = ([byte])::with_length(READ_SIZE)
                    {
                        let (n, err) = r.read(buf)
                        if n != READ_SIZE or err != nil {
                            t.errorf("Read() = (%d, %v); want (%d, nil)", n, err, READ_SIZE)
                        }
                    }
                    c.send(buf)
                }() }
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < COUNT {
                {
                    let (n, err) = w.write(INPUT as [byte])
                    if n != INPUT.length() or err != nil {
                        t.errorf("Write() = (%d, %v); want (%d, nil)", n, err, INPUT.length())
                    }
                }
                i += 1
            }
        }
        let mutable got = ([byte])::with_capacity(COUNT * INPUT.length())
        {
            let mutable i = 0
            while i < c.capacity() {
                got = got.extend(c.receive())
                i += 1
            }
        }
        got = sort_bytes_in_groups(got, READ_SIZE)
        let mutable want = bytes::repeat(INPUT as [byte], COUNT)
        want = sort_bytes_in_groups(want, READ_SIZE)
        if got as string != want as string {
            t.errorf("got: %q; want: %q", got, want)
        }
    })
}

function sort_bytes_in_groups(mutable b: [byte], n: integer) -> [byte] {
    let mutable groups: [[byte]] = nil
    while b.length() > 0 {
        groups = groups.appending(b[..<n])
        b = b[n..]
    }
    slices::sort_func(groups, bytes::compare)
    return bytes::join(groups, nil)
}

let mutable r_sink: &PipeReader

let mutable w_sink: &PipeWriter

export function test_pipe_allocations(mutable t: &testing::T) {
    let num_allocs = testing::allocs_per_run(10, function() {
        (r_sink, w_sink) = pipe()
    })
    let expected_allocs = 4
    if num_allocs as integer > expected_allocs {
        t.fatalf("too many allocations for io.Pipe() call: %f", num_allocs)
    }
}

struct TestError1_pipe_test_0 {
    error_field: Error,
}

export function (self_recv: TestError1_pipe_test_0).error() -> string {
    return self_recv.error_field.error()
}

struct TestError2_pipe_test_1 {
    error_field: Error,
}

export function (self_recv: TestError2_pipe_test_1).error() -> string {
    return self_recv.error_field.error()
}
