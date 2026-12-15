// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/compress/flate/writer_test.x
module flate

import bytes
import fmt
import io
import math
import math.rand
import runtime
import testing

export function benchmark_encode(b: &testing::B) {
    do_bench(b, function(mutable b: &testing::B, mutable buf0: [byte], level: integer, n: integer) {
        b.stop_timer()
        b.set_bytes(n as int64)
        let buf1 = ([byte])::with_length(n)
        {
            let mutable i = 0
            while i < n {
                if buf0.length() > n - i {
                    buf0 = buf0[..<n - i]
                }
                buf1[i..].copy_from(buf0)
                i += buf0.length()
            }
        }
        buf0 = nil
        let (mutable w, err) = new_writer(io::discard, level)
        if err != nil {
            b.fatal(err)
        }
        runtime::gc()
        b.start_timer()
        {
            let mutable i = 0
            while i < b.n {
                w.reset(io::discard)
                w.write(buf1)
                w.close()
                i += 1
            }
        }
    })
}

export function benchmark_writer_mem_usage(mutable b: &testing::B) {
    let data = ([byte])::with_length(100000)
    {
        let mutable level_iter_0 = HUFFMAN_ONLY
        while level_iter_0 <= BEST_COMPRESSION {
            let mutable level = level_iter_0
            b.run(fmt::sprintf("level=%d", level), function(mutable b: &testing::B) {
                let mutable zr: &Writer = nil
                let mutable err: Error = nil
                b.report_allocs()
                while b.loop() {
                    (zr, err) = new_writer(io::discard, level)
                    if err != nil {
                        b.fatal(err)
                    }
                    zr.write(data)
                    zr.close()
                }
            })
            level_iter_0 += 1
        }
    }
}

// ErrorWriter is a writer that fails after N writes.
struct ErrorWriter {
    export n: integer,
}

export function (mutable e: &ErrorWriter).write(b: [byte]) -> (integer, Error) {
    if e.n <= 0 {
        return (0, io::err_closed_pipe)
    }
    e.n -= 1
    return (b.length(), nil)
}

// Test if errors from the underlying writer is passed upwards.
export function test_write_error(mutable t: &testing::T) {
    t.parallel()
    let mutable buf = &bytes::Buffer {}
    let mutable n = 65536
    if not testing::short() {
        n *= 4
    }
    {
        let mutable i = 0
        while i < n {
            fmt::fprintf(buf, "asdasfasf%d%dfghfgujyut%dyutyu\n", i, i, i)
            i += 1
        }
    }
    let in = buf.bytes()
    let copy_buffer = ([byte])::with_length(128)
    for l in 0..<10 {
        {
            let mutable fail = 1
            while fail <= 256 {
                let ew = &ErrorWriter { n: fail }
                let (mutable w, mutable err) = new_writer(ew, l)
                if err != nil {
                    t.fatalf("NewWriter: level %d: %v", l, err)
                }
                let (n, _re_1_1) = io::copy_buffer(w, Anon_writer_test_2 { reader: bytes::new_buffer(in) }, copy_buffer)
                err = _re_1_1
                if err == nil {
                    t.fatalf("Level %d: Expected an error, writer was %#v", l, ew)
                }
                let (mutable n2, _re_3_1) = w.write([1, 2, 2, 3, 4, 5])
                err = _re_3_1
                if n2 != 0 {
                    t.fatal("Level", l, "Expected 0 length write, got", n)
                }
                if err == nil {
                    t.fatal("Level", l, "Expected an error")
                }
                err = w.flush()
                if err == nil {
                    t.fatal("Level", l, "Expected an error on flush")
                }
                err = w.close()
                if err == nil {
                    t.fatal("Level", l, "Expected an error on close")
                }
                w.reset(io::discard)
                (n2, err) = w.write([1, 2, 3, 4, 5, 6])
                if err != nil {
                    t.fatal("Level", l, "Got unexpected error after reset:", err)
                }
                if n2 == 0 {
                    t.fatal("Level", l, "Got 0 length write, expected > 0")
                }
                if testing::short() {
                    return
                }
                fail *= 2
            }
        }
    }
}

// Test if errors from the underlying writer is passed upwards.
export function test_writer_reset_inner(mutable t: &testing::T) {
    let mutable buf = &bytes::Buffer {}
    let mutable n = 65536
    if not testing::short() {
        n *= 4
    }
    {
        let mutable i = 0
        while i < n {
            fmt::fprintf(buf, "asdasfasf%d%dfghfgujyut%dyutyu\n", i, i, i)
            i += 1
        }
    }
    let in = buf.bytes()
    for l in 0..<10 {
        let l = l
        if testing::short() and l > 1 {
            break
        }
        t.run(fmt::sprintf("level=%d", l), function(mutable t: &testing::T) {
            t.parallel()
            let mutable offset = 1
            if testing::short() {
                offset = 256
            }
            while offset <= 256 {
                let (mutable w, mutable err) = new_writer(io::discard, l)
                if err != nil {
                    t.fatalf("NewWriter: level %d: %v", l, err)
                }
                if w.d.fast == nil {
                    t.skip("Not Fast...")
                    return
                }
                {
                    let mutable i = 0
                    while i < (BUFFER_RESET - in.length() - offset - MAX_MATCH_OFFSET) / MAX_MATCH_OFFSET {
                        w.d.fast.reset()
                        i += 1
                    }
                }
                w.d.fast.reset()
                (_, err) = w.write(in)
                if err != nil {
                    t.fatal(err)
                }
                for _ in 0..<50 {
                    w.d.fast.reset()
                }
                w.d.fast.reset()
                (_, err) = w.write(in)
                if err != nil {
                    t.fatal(err)
                }
                for _ in 0..<(math::MAX_UINT32 - BUFFER_RESET) / MAX_MATCH_OFFSET {
                    w.d.fast.reset()
                }
                (_, err) = w.write(in)
                if err != nil {
                    t.fatal(err)
                }
                err = w.close()
                if err != nil {
                    t.fatal(err)
                }
                offset *= 2
            }
        })
    }
}

// Test if two runs produce identical results
// even when writing different sizes to the Writer.
export function test_deterministic(mutable t: &testing::T) {
    t.parallel()
    {
        let mutable i_iter_4 = 0
        while i_iter_4 <= 9 {
            let mutable i = i_iter_4
            t.run(fmt::sprint("L", i), function(t: &testing::T) {
                test_deterministic_inner(i, t)
            })
            i_iter_4 += 1
        }
    }
    t.run("LM2", function(t: &testing::T) {
        test_deterministic_inner(-2, t)
    })
}

function test_deterministic_inner(i: integer, mutable t: &testing::T) {
    t.parallel()
    let mutable length = MAX_STORE_BLOCK_SIZE * 30 + 500
    if testing::short() {
        length /= 10
    }
    let mutable rng = rand::new(rand::new_source(1))
    let mutable t1 = ([byte])::with_length(length)
    for i in 0..<t1.length() {
        t1[i] = (rng.int63() & 7) as byte
    }
    let mutable b1 = bytes::Buffer {}
    let mutable br = bytes::new_buffer(t1)
    let (mutable w, mutable err) = new_writer(&b1, i)
    if err != nil {
        t.fatal(err)
    }
    let mutable cbuf = ([byte])::with_length(787)
    (_, err) = io::copy_buffer(w, Anon_writer_test_5 { reader: br }, cbuf)
    if err != nil {
        t.fatal(err)
    }
    w.close()
    let mutable b2 = bytes::Buffer {}
    cbuf = ([byte])::with_length(81761)
    let br2 = bytes::new_buffer(t1)
    let (mutable w2, _re_6_1) = new_writer(&b2, i)
    err = _re_6_1
    if err != nil {
        t.fatal(err)
    }
    (_, err) = io::copy_buffer(w2, Anon_writer_test_7 { reader: br2 }, cbuf)
    if err != nil {
        t.fatal(err)
    }
    w2.close()
    let b1b = b1.bytes()
    let b2b = b2.bytes()
    if not bytes::equal(b1b, b2b) {
        t.errorf("level %d did not produce deterministic result, result mismatch, len(a) = %d, len(b) = %d", i, b1b.length(), b2b.length())
    }
    let mutable b3 = bytes::Buffer {}
    br = bytes::new_buffer(t1)
    (w, err) = new_writer(&b3, i)
    if err != nil {
        t.fatal(err)
    }
    (_, err) = br.write_to(w)
    if err != nil {
        t.fatal(err)
    }
    w.close()
    let b3b = b3.bytes()
    if not bytes::equal(b1b, b3b) {
        t.errorf("level %d (io.WriterTo) did not produce deterministic result, result mismatch, len(a) = %d, len(b) = %d", i, b1b.length(), b3b.length())
    }
}

// test_deflate_fast_reset will test that encoding is consistent
// across a warparound of the table offset.
// See https://github.com/golang/go/issues/34121
export function test_deflate_fast_reset(mutable t: &testing::T) {
    let mutable buf = &bytes::Buffer {}
    let n = 65536
    {
        let mutable i = 0
        while i < n {
            fmt::fprintf(buf, "asdfasdfasdfasdf%d%dfghfgujyut%dyutyu\n", i, i, i)
            i += 1
        }
    }
    // This is specific to level 1.
    const LEVEL = 1
    let in = buf.bytes()
    let mutable offset = 1
    if testing::short() {
        offset = 256
    }
    let mutable want = bytes::Buffer {}
    let (mutable w, err) = new_writer(&want, LEVEL)
    if err != nil {
        t.fatalf("NewWriter: level %d: %v", LEVEL, err)
    }
    w.write(in)
    w.write(in)
    w.write(in)
    w.close()
    while offset <= 256 {
        let (mutable w, mutable err) = new_writer(io::discard, LEVEL)
        if err != nil {
            t.fatalf("NewWriter: level %d: %v", LEVEL, err)
        }
        {
            let mutable i = 0
            while i < (BUFFER_RESET - in.length() - offset - MAX_MATCH_OFFSET) / MAX_MATCH_OFFSET {
                w.d.reset(nil)
                i += 1
            }
        }
        let mutable got = bytes::Buffer {}
        w.reset(&got)
        {
            let mutable i = 0
            while i < 3 {
                (_, err) = w.write(in)
                if err != nil {
                    t.fatal(err)
                }
                i += 1
            }
        }
        err = w.close()
        if err != nil {
            t.fatal(err)
        }
        if not bytes::equal(got.bytes(), want.bytes()) {
            t.fatalf("output did not match at wraparound, len(want)  = %d, len(got) = %d", want.len(), got.len())
        }
        offset *= 2
    }
}

struct Anon_writer_test_2 {
    export reader: io::Reader,
}

export function (self_recv: Anon_writer_test_2).read(p: [byte]) -> (integer, Error) {
    return self_recv.reader.read(p)
}

struct Anon_writer_test_5 {
    export reader: io::Reader,
}

export function (self_recv: Anon_writer_test_5).read(p: [byte]) -> (integer, Error) {
    return self_recv.reader.read(p)
}

struct Anon_writer_test_7 {
    export reader: io::Reader,
}

export function (self_recv: Anon_writer_test_7).read(p: [byte]) -> (integer, Error) {
    return self_recv.reader.read(p)
}
