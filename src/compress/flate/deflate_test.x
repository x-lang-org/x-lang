// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/compress/flate/deflate_test.x
module flate

import bytes
import errors
import fmt
import internal.testenv
import io
import math.rand
import os
import reflect
import runtime.debug
import strconv
import strings
import sync
import testing

struct DeflateTest {
    in: [byte],
    level: integer,
    out: [byte],
}

struct DeflateInflateTest {
    in: [byte],
}

struct ReverseBitsTest {
    in: uint16,
    bit_count: uint8,
    out: uint16,
}

let deflate_tests: [&DeflateTest] = [
    &DeflateTest { in: ([byte])::with_length(0), level: 0, out: [0x3, 0x0] },
    &DeflateTest { in: [0x11], level: BEST_COMPRESSION, out: [0x12, 0x4, 0xc, 0x0] },
    &DeflateTest { in: [0x11], level: BEST_COMPRESSION, out: [0x12, 0x4, 0xc, 0x0] },
    &DeflateTest { in: [0x11], level: BEST_COMPRESSION, out: [0x12, 0x4, 0xc, 0x0] },
    &DeflateTest { in: [0x11], level: 0, out: [0x0, 0x1, 0x0, 0xfe, 0xff, 0x11, 0x3, 0x0] },
    &DeflateTest { in: [0x11, 0x12], level: 0, out: [0x0, 0x2, 0x0, 0xfd, 0xff, 0x11, 0x12, 0x3, 0x0] },
    &DeflateTest { in: [0x11, 0x11, 0x11, 0x11, 0x11, 0x11, 0x11, 0x11], level: 0, out: [0x0, 0x8, 0x0, 0xf7, 0xff, 0x11, 0x11, 0x11, 0x11, 0x11, 0x11, 0x11, 0x11, 0x3, 0x0] },
    &DeflateTest { in: ([byte])::with_length(0), level: 1, out: [0x3, 0x0] },
    &DeflateTest { in: [0x11], level: BEST_COMPRESSION, out: [0x12, 0x4, 0xc, 0x0] },
    &DeflateTest { in: [0x11, 0x12], level: BEST_COMPRESSION, out: [0x12, 0x14, 0x2, 0xc, 0x0] },
    &DeflateTest { in: [0x11, 0x11, 0x11, 0x11, 0x11, 0x11, 0x11, 0x11, 0x11], level: BEST_COMPRESSION, out: [0x12, 0x84, 0x1, 0xc0, 0x0] },
    &DeflateTest { in: ([byte])::with_length(0), level: 9, out: [0x3, 0x0] },
    &DeflateTest { in: [0x11], level: 9, out: [0x12, 0x4, 0xc, 0x0] },
    &DeflateTest { in: [0x11, 0x12], level: 9, out: [0x12, 0x14, 0x2, 0xc, 0x0] },
    &DeflateTest { in: [0x11, 0x11, 0x11, 0x11, 0x11, 0x11, 0x11, 0x11, 0x11], level: 9, out: [0x12, 0x84, 0x1, 0xc0, 0x0] }
]

let deflate_inflate_tests: [&DeflateInflateTest] = [
    &DeflateInflateTest { in: ([byte])::with_length(0) }, &DeflateInflateTest { in: [0x11] },
    &DeflateInflateTest { in: [0x11, 0x12] },
    &DeflateInflateTest { in: [0x11, 0x11, 0x11, 0x11, 0x11, 0x11, 0x11, 0x11] },
    &DeflateInflateTest { in: [0x11, 0x10, 0x13, 0x41, 0x21, 0x21, 0x41, 0x13, 0x87, 0x78, 0x13] },
    &DeflateInflateTest { in: large_data_chunk() }
]

let reverse_bits_tests: [&ReverseBitsTest] = [
    &ReverseBitsTest { in: 1, bit_count: 1, out: 1 },
    &ReverseBitsTest { in: 1, bit_count: 2, out: 2 },
    &ReverseBitsTest { in: 1, bit_count: 3, out: 4 },
    &ReverseBitsTest { in: 1, bit_count: 4, out: 8 },
    &ReverseBitsTest { in: 1, bit_count: 5, out: 16 },
    &ReverseBitsTest { in: 17, bit_count: 5, out: 17 },
    &ReverseBitsTest { in: 257, bit_count: 9, out: 257 },
    &ReverseBitsTest { in: 29, bit_count: 5, out: 23 }
]

function large_data_chunk() -> [byte] {
    let mutable result = ([byte])::with_length(100000)
    for i in 0..<result.length() {
        result[i] = ((i * i) & 0xFF) as byte
    }
    return result
}

export function test_bulk_hash4(mutable t: &testing::T) {
    for x in deflate_tests {
        let mutable y = x.out
        if y.length() < MIN_MATCH_LENGTH {
            continue
        }
        y = y.extend(y)
        {
            let mutable j = 4
            while j < y.length() {
                let y = y[..<j]
                let mutable dst = ([uint32])::with_length(y.length() - MIN_MATCH_LENGTH + 1)
                for i in 0..<dst.length() {
                    dst[i] = (i + 100) as uint32
                }
                bulk_hash4(y, dst)
                for (i, got) in dst {
                    let want = hash4(y[i..])
                    if got != want and got == (i as uint32) + 100 {
                        t.errorf("Len:%d Index:%d, want 0x%08x but not modified", y.length(), i, want)
                    } else if got != want {
                        t.errorf("Len:%d Index:%d, got 0x%08x want:0x%08x", y.length(), i, got, want)
                    }
                }
                j += 1
            }
        }
    }
}

export function test_deflate(mutable t: &testing::T) {
    for (i, h) in deflate_tests {
        let mutable buf = bytes::Buffer {}
        let (mutable w, err) = new_writer(&buf, h.level)
        if err != nil {
            t.errorf("NewWriter: %v", err)
            continue
        }
        w.write(h.in)
        w.close()
        if not bytes::equal(buf.bytes(), h.out) {
            t.errorf("%d: Deflate(%d, %x) =\n%#v\nwant\n%#v", i, h.level, h.in, buf.bytes(), h.out)
        }
    }
}

export function test_writer_close(mutable t: &testing::T) {
    let mutable b = &bytes::Buffer {}
    let (mutable zw, err) = new_writer(b, 6)
    if err != nil {
        t.fatalf("NewWriter: %v", err)
    }
    {
        let (c, err) = zw.write("Test" as [byte])
        if err != nil or c != 4 {
            t.fatalf("Write to not closed writer: %s, %d", err, c)
        }
    }
    {
        let err = zw.close()
        if err != nil {
            t.fatalf("Close: %v", err)
        }
    }
    let after_close = b.len()
    {
        let (c, err) = zw.write("Test" as [byte])
        if err == nil or c != 0 {
            t.fatalf("Write to closed writer: %v, %d", err, c)
        }
    }
    {
        let err = zw.flush()
        if err == nil {
            t.fatalf("Flush to closed writer: %s", err)
        }
    }
    {
        let err = zw.close()
        if err != nil {
            t.fatalf("Close: %v", err)
        }
    }
    if after_close != b.len() {
        t.fatalf("Writer wrote data after close. After close: %d. After writes on closed stream: %d", after_close, b.len())
    }
}

// A sparseReader returns a stream consisting of 0s followed by 1<<16 1s.
// This tests missing hash references in a very large input.
struct SparseReader {
    l: int64,
    cur: int64,
}

export function (mutable r: &SparseReader).read(mutable b: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let err: Error = nil
    if r.cur >= r.l {
        return (0, io::eof)
    }
    n = b.length()
    let mutable cur = r.cur + (n as int64)
    if cur > r.l {
        n -= (cur - r.l) as integer
        cur = r.l
    }
    for i in 0..<b[0..<n].length() {
        if r.cur + (i as int64) >= r.l - (1 << 16) {
            b[i] = 1
        } else {
            b[i] = 0
        }
    }
    r.cur = cur
    return (n, err)
}

export function test_very_long_sparse_chunk(mutable t: &testing::T) {
    if testing::short() {
        t.skip("skipping sparse chunk during short test")
    }
    let mutable buf = bytes::Buffer {}
    let (w, mutable err) = new_writer(&buf, 1)
    if err != nil {
        t.errorf("NewWriter: %v", err)
        return
    }
    {
        (_, err) = io::copy(w, &SparseReader { l: 23e8 })
        if err != nil {
            t.errorf("Compress failed: %v", err)
            return
        }
    }
}

struct SyncBuffer {
    buf: bytes::Buffer,
    mu: sync::RWMutex,
    closed: boolean,
    ready: Channel<boolean>,
}

function new_sync_buffer() -> &SyncBuffer {
    return &SyncBuffer { ready: Channel<boolean>::new(1) }
}

export function (mutable b: &SyncBuffer).read(p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    loop {
        b.mu.r_lock()
        (n, err) = b.buf.read(p)
        b.mu.r_unlock()
        if n > 0 or b.closed {
            return (n, err)
        }
        b.ready.receive()
    }
}

function (b: &SyncBuffer).signal() {
    wait race {
        b.ready.send(true) => {
        }
        _ => {
        }
    }
}

export function (mutable b: &SyncBuffer).write(p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    (n, err) = b.buf.write(p)
    b.signal()
    return (n, err)
}

export function (mutable b: &SyncBuffer).write_mode() {
    b.mu.lock()
}

export function (mutable b: &SyncBuffer).read_mode() {
    b.mu.unlock()
    b.signal()
}

export function (mutable b: &SyncBuffer).close() -> Error {
    b.closed = true
    b.signal()
    return nil
}

function test_sync(mutable t: &testing::T, level: integer, input: [byte], name: string) {
    if input.length() == 0 {
        return
    }
    t.logf("--testSync %d, %d, %s", level, input.length(), name)
    let mutable buf = new_sync_buffer()
    let buf1 = &bytes::Buffer {}
    buf.write_mode()
    let (mutable w, mutable err) = new_writer(io::multi_writer(buf, buf1), level)
    if err != nil {
        t.errorf("NewWriter: %v", err)
        return
    }
    let mutable r = new_reader(buf)
    for i in 0..<2 {
        let mutable lo: integer = 0
        let mutable hi: integer = 0
        if i == 0 {
            (lo, hi) = (0, (input.length() + 1) / 2)
        } else {
            (lo, hi) = ((input.length() + 1) / 2, input.length())
        }
        t.logf("#%d: write %d-%d", i, lo, hi)
        {
            let (_, err) = w.write(input[lo..<hi])
            if err != nil {
                t.errorf("testSync: write: %v", err)
                return
            }
        }
        if i == 0 {
            {
                let err = w.flush()
                if err != nil {
                    t.errorf("testSync: flush: %v", err)
                    return
                }
            }
        } else {
            {
                let err = w.close()
                if err != nil {
                    t.errorf("testSync: close: %v", err)
                }
            }
        }
        buf.read_mode()
        let out = ([byte])::with_length(hi - lo + 1)
        let (m, err) = io::read_at_least(r, out, hi - lo)
        t.logf("#%d: read %d", i, m)
        if m != hi - lo or err != nil {
            t.errorf("testSync/%d (%d, %d, %s): read %d: %d, %v (%d left)", i, level, input.length(), name, hi - lo, m, err, buf.buf.len())
            return
        }
        if not bytes::equal(input[lo..<hi], out[..<hi - lo]) {
            t.errorf("testSync/%d: read wrong bytes: %x vs %x", i, input[lo..<hi], out[..<hi - lo])
            return
        }
        buf.write_mode()
    }
    buf.read_mode()
    let mutable out = ([byte])::with_length(10)
    {
        let (n, err) = r.read(out)
        if n > 0 or err != io::eof {
            t.errorf("testSync (%d, %d, %s): final Read: %d, %v (hex: %x)", level, input.length(), name, n, err, out[0..<n])
        }
    }
    if buf.buf.len() != 0 {
        t.errorf("testSync (%d, %d, %s): extra data at end", level, input.length(), name)
    }
    r.close()
    r = new_reader(buf1)
    (out, err) = io::read_all(r)
    if err != nil {
        t.errorf("testSync: read: %s", err)
        return
    }
    r.close()
    if not bytes::equal(input, out) {
        t.errorf("testSync: decompress(compress(data)) != data: level=%d input=%s", level, name)
    }
}

function test_to_from_with_level_and_limit(mutable t: &testing::T, level: integer, input: [byte], name: string, limit: integer) {
    let mutable buffer = bytes::Buffer {}
    let (mutable w, mutable err) = new_writer(&buffer, level)
    if err != nil {
        t.errorf("NewWriter: %v", err)
        return
    }
    w.write(input)
    w.close()
    if limit > 0 {
        t.logf("level: %d - Size:%.2f%%, %d b\n", level, ((buffer.len() * 100) as float) / (limit as float), buffer.len())
    }
    if limit > 0 and buffer.len() > limit {
        t.errorf("level: %d, len(compress(data)) = %d > limit = %d", level, buffer.len(), limit)
    }
    let r = new_reader(&buffer)
    let (out, _re_0_1) = io::read_all(r)
    err = _re_0_1
    if err != nil {
        t.errorf("read: %s", err)
        return
    }
    r.close()
    if not bytes::equal(input, out) {
        t.errorf("decompress(compress(data)) != data: level=%d input=%s", level, name)
        return
    }
    test_sync(t, level, input, name)
}

function test_to_from_with_limit(t: &testing::T, input: [byte], name: string, limit: [integer; 11]) {
    for i in 0..<10 {
        test_to_from_with_level_and_limit(t, i, input, name, limit[i])
    }
    test_to_from_with_level_and_limit(t, -2, input, name, limit[10])
}

export function test_deflate_inflate(mutable t: &testing::T) {
    t.parallel()
    for (i, h) in deflate_inflate_tests {
        if testing::short() and h.in.length() > 10000 {
            continue
        }
        test_to_from_with_limit(t, h.in, fmt::sprintf("#%d", i), ([integer; 11])::zero())
    }
}

export function test_reverse_bits(mutable t: &testing::T) {
    for h in reverse_bits_tests {
        {
            let v = reverse_bits(h.in, h.bit_count)
            if v != h.out {
                t.errorf("reverseBits(%v,%v) = %v, want %v", h.in, h.bit_count, v, h.out)
            }
        }
    }
}

struct DeflateInflateStringTest {
    filename: string,
    label: string,
    limit: [integer; 11],
}

let deflate_inflate_string_tests: [DeflateInflateStringTest] = [DeflateInflateStringTest { filename: "../testdata/e.txt", label: "2.718281828...", limit: ([integer; 11]) { 100018, 67900, 50960, 51150, 50930, 50790, 50790, 50790, 50790, 50790, 43683 + 100 } }, DeflateInflateStringTest { filename: "../../testdata/Isaac.Newton-Opticks.txt", label: "Isaac.Newton-Opticks", limit: ([integer; 11]) { 567248, 218338, 201354, 199101, 190627, 182587, 179765, 174982, 173422, 173422, 325240 } }]

export function test_deflate_inflate_string(mutable t: &testing::T) {
    t.parallel()
    if testing::short() and testenv::builder() == "" {
        t.skip("skipping in short mode")
    }
    for test in deflate_inflate_string_tests {
        let (gold, err) = os::read_file(test.filename)
        if err != nil {
            t.error(err)
        }
        test_to_from_with_limit(t, gold, test.label, test.limit)
        if testing::short() {
            break
        }
    }
}

export function test_reader_dict(mutable t: &testing::T) {
    const DICT = "hello world"
    const TEXT = "hello again world"
    let mutable b = bytes::Buffer {}
    let (mutable w, mutable err) = new_writer(&b, 5)
    if err != nil {
        t.fatalf("NewWriter: %v", err)
    }
    w.write(DICT as [byte])
    w.flush()
    b.reset()
    w.write(TEXT as [byte])
    w.close()
    let r = new_reader_dict(&b, DICT as [byte])
    let (data, _re_1_1) = io::read_all(r)
    err = _re_1_1
    if err != nil {
        t.fatal(err)
    }
    if data as string != "hello again world" {
        t.fatalf("read returned %q want %q", data as string, TEXT)
    }
}

export function test_writer_dict(mutable t: &testing::T) {
    const DICT = "hello world Lorem ipsum dolor sit amet, consectetur adipiscing elit, sed do eiusmod tempor incididunt ut labore et dolore magna aliqua."
    const TEXT = "hello world again Lorem ipsum dolor sit amet"
    {
        let mutable l_iter_2 = 4
        while l_iter_2 < 9 {
            let mutable l = l_iter_2
            t.run(fmt::sprintf("level=%d", l), function(mutable t: &testing::T) {
                let mutable b = bytes::Buffer {}
                let (mutable w, err) = new_writer(&b, l)
                if err != nil {
                    t.fatalf("NewWriter: %v", err)
                }
                w.write(DICT as [byte])
                w.flush()
                b.reset()
                w.write(TEXT as [byte])
                w.close()
                let mutable b1 = bytes::Buffer {}
                (w, _) = new_writer_dict(&b1, l, DICT as [byte])
                w.write(TEXT as [byte])
                w.close()
                if not bytes::equal(b1.bytes(), b.bytes()) {
                    t.errorf("writer wrote\n%v\n want\n%v", b1.bytes(), b.bytes())
                }
            })
            l_iter_2 += 1
        }
    }
}

// test_non_compressed_block_doesnt_leak_dict checks that the dictionary isn't sent when
// sending a non-compressed block. See https://go.dev/issue/80538
export function test_non_compressed_block_doesnt_leak_dict(mutable t: &testing::T) {
    let data = ([byte])::with_length(763)
    rand::new(rand::new_source(42)).read(data)
    let dict = "0123456789abcdefghij" as [byte]
    for l in 0..<BEST_COMPRESSION + 1 {
        t.run(fmt::sprintf("level=%d", l), function(mutable t: &testing::T) {
            let mutable b = bytes::Buffer {}
            let (mutable w, mutable err) = new_writer_dict(&b, l, dict)
            if err != nil {
                t.fatalf("NewWriterDict: %v", err)
            }
            {
                let (_, err) = w.write(data)
                if err != nil {
                    t.fatalf("Write: %v", err)
                }
            }
            {
                let err = w.close()
                if err != nil {
                    t.fatalf("Close: %v", err)
                }
            }
            let (got, _re_3_1) = io::read_all(new_reader_dict(&b, dict))
            err = _re_3_1
            if err != nil {
                t.fatalf("NewReaderDict: %v", err)
            }
            if not bytes::equal(got, data) {
                t.errorf("round trip mismatch: got %d bytes, want %d (dictionary emitted: %v)", got.length(), data.length(), bytes::has_prefix(got, dict))
            }
            if b.len() != 0 {
                t.errorf("compressed stream not fully consumed: %d bytes left", b.len())
            }
        })
    }
}

// See https://golang.org/issue/2508
export function test_regression2508(mutable t: &testing::T) {
    if testing::short() {
        t.logf("test disabled with -short")
        return
    }
    let (mutable w, err) = new_writer(io::discard, 1)
    if err != nil {
        t.fatalf("NewWriter: %v", err)
    }
    let buf = ([byte])::with_length(1024)
    for _ in 0..<131072 {
        {
            let (_, err) = w.write(buf)
            if err != nil {
                t.fatalf("writer failed: %v", err)
            }
        }
    }
    w.close()
}

export function test_writer_reset(mutable t: &testing::T) {
    t.parallel()
    {
        let mutable level = -2
        while level <= 9 {
            if level == -1 {
                level += 1
            }
            if testing::short() and level > 1 {
                break
            }
            let (mutable w, mutable err) = new_writer(io::discard, level)
            if err != nil {
                t.fatalf("NewWriter: %v", err)
            }
            let buf = "hello world" as [byte]
            let mutable n = 1024
            if testing::short() {
                n = 10
            }
            {
                let mutable i = 0
                while i < n {
                    w.write(buf)
                    i += 1
                }
            }
            w.reset(io::discard)
            let (mutable wref, _re_4_1) = new_writer(io::discard, level)
            err = _re_4_1
            if err != nil {
                t.fatalf("NewWriter: %v", err)
            }
            (w.d.fill, wref.d.fill) = (nil, nil)
            (w.d.step, wref.d.step) = (nil, nil)
            (w.d.state, wref.d.state) = (nil, nil)
            (w.d.fast, wref.d.fast) = (nil, nil)
            if w.d.tokens.n != 0 {
                t.errorf("level %d Writer not reset after Reset. %d tokens were present", level, w.d.tokens.n)
            }
            w.d.tokens = wref.d.tokens
            w.d.window = wref.d.window
            if not reflect::deep_equal(w, wref) {
                t.errorf("level %d Writer not reset after Reset", level)
            }
            level += 1
        }
    }
    {
        let mutable i_iter_5 = HUFFMAN_ONLY
        while i_iter_5 <= BEST_COMPRESSION {
            let mutable i = i_iter_5
            test_reset_output(t, fmt::sprintf("dict=0/level=%d", i), function(w: io::Writer) -> (&Writer, Error) {
                return new_writer(w, i)
            })
            i_iter_5 += 1
        }
    }
    let dict = strings::repeat("we are the world - how are you?", 3) as [byte]
    {
        let mutable i_iter_6 = HUFFMAN_ONLY
        while i_iter_6 <= BEST_COMPRESSION {
            let mutable i = i_iter_6
            test_reset_output(t, fmt::sprintf("dict=1/level=%d", i), function(w: io::Writer) -> (&Writer, Error) {
                return new_writer_dict(w, i, dict)
            })
            i_iter_6 += 1
        }
    }
}

function test_reset_output(mutable t: &testing::T, name: string, new_writer: (io::Writer) -> (&Writer, Error)) {
    t.run(name, function(mutable t: &testing::T) {
        let mutable buf = &bytes::Buffer {}
        let (mutable w, err) = new_writer(buf)
        if err != nil {
            t.fatalf("NewWriter: %v", err)
        }
        let b = "hello world - how are you doing?" as [byte]
        for _ in 0..<1024 {
            w.write(b)
        }
        w.close()
        let out1 = buf.bytes()
        let mutable buf2 = &bytes::Buffer {}
        w.reset(buf2)
        for _ in 0..<1024 {
            w.write(b)
        }
        w.close()
        let out2 = buf2.bytes()
        if out1.length() != out2.length() {
            t.errorf("got %d, expected %d bytes", out2.length(), out1.length())
            return
        }
        if not bytes::equal(out1, out2) {
            let mutable mm = 0
            for (i, b) in out1[..<out2.length()] {
                if b != out2[i] {
                    t.errorf("mismatch index %d: %02x, expected %02x", i, out2[i], b)
                }
                mm += 1
                if mm == 10 {
                    t.fatal("Stopping")
                }
            }
        }
        t.logf("got %d bytes", out1.length())
    })
}

// test_best_speed tests that round-tripping through deflate and then inflate
// recovers the original input. The Write sizes are near the thresholds in the
// compressor.encSpeed method (0, 16, 128), as well as near maxStoreBlockSize
// (65535).
export function test_best_speed(mutable t: &testing::T) {
    t.parallel()
    let mutable abc = ([byte])::with_length(128)
    for i in 0..<abc.length() {
        abc[i] = i as byte
    }
    let abcabc = bytes::repeat(abc, 131072 / abc.length())
    let mutable want: [byte] = nil
    let test_cases: [[integer]] = [
        [65536, 0], [65536, 1], [65536, 1, 256], [65536, 1, 65536], [65536, 14], [65536, 15],
        [65536, 16], [65536, 16, 256], [65536, 16, 65536], [65536, 127], [65536, 128],
        [65536, 128, 256], [65536, 128, 65536], [65536, 129], [65536, 65536, 256],
        [65536, 65536, 65536]
    ]
    for (i, tc) in test_cases {
        if testing::short() and i >= 6 {
            break
        }
        for first_n in (([integer]) { 1, 65534, 65535, 65536, 65537, 131072 }) {
            tc[0] = first_n
            label 'outer:
            for flush in (([boolean]) { false, true }) {
                let buf = &bytes::Buffer {}
                want = want[..<0]
                let (mutable w, mutable err) = new_writer(buf, BEST_SPEED)
                if err != nil {
                    t.errorf("i=%d, firstN=%d, flush=%t: NewWriter: %v", i, first_n, flush, err)
                    continue
                }
                for n in tc {
                    want = want.extend(abcabc[..<n])
                    {
                        let (_, err) = w.write(abcabc[..<n])
                        if err != nil {
                            t.errorf("i=%d, firstN=%d, flush=%t: Write: %v", i, first_n, flush, err)
                            continue 'outer
                        }
                    }
                    if not flush {
                        continue
                    }
                    {
                        let err = w.flush()
                        if err != nil {
                            t.errorf("i=%d, firstN=%d, flush=%t: Flush: %v", i, first_n, flush, err)
                            continue 'outer
                        }
                    }
                }
                {
                    let err = w.close()
                    if err != nil {
                        t.errorf("i=%d, firstN=%d, flush=%t: Close: %v", i, first_n, flush, err)
                        continue
                    }
                }
                let r = new_reader(buf)
                let (got, _re_7_1) = io::read_all(r)
                err = _re_7_1
                if err != nil {
                    t.errorf("i=%d, firstN=%d, flush=%t: ReadAll: %v", i, first_n, flush, err)
                    continue
                }
                r.close()
                if not bytes::equal(got, want) {
                    t.errorf("i=%d, firstN=%d, flush=%t: corruption during deflate-then-inflate", i, first_n, flush)
                    continue
                }
            }
        }
    }
}

let err_io = errors::new("IO error")

// FailWriter fails with errIO exactly at the nth call to Write.
struct FailWriter {
    n: integer,
}

export function (mutable w: &FailWriter).write(b: [byte]) -> (integer, Error) {
    w.n -= 1
    if w.n == -1 {
        return (0, err_io)
    }
    return (b.length(), nil)
}

export function test_writer_persistent_write_error(mutable t: &testing::T) {
    t.parallel()
    let (mutable d, mutable err) = os::read_file("../../testdata/Isaac.Newton-Opticks.txt")
    if err != nil {
        t.fatalf("ReadFile: %v", err)
    }
    d = d[..<10000]
    let (mutable zw, _re_8_1) = new_writer(nil, DEFAULT_COMPRESSION)
    err = _re_8_1
    if err != nil {
        t.fatalf("NewWriter: %v", err)
    }
    {
        let mutable i = 0
        while i < 1000 {
            let fw = &FailWriter { n: i }
            zw.reset(fw)
            let (_, werr) = zw.write(d)
            let cerr = zw.close()
            let ferr = zw.flush()
            if werr != err_io and werr != nil {
                t.errorf("test %d, mismatching Write error: got %v, want %v", i, werr, err_io)
            }
            if cerr != err_io and fw.n < 0 {
                t.errorf("test %d, mismatching Close error: got %v, want %v", i, cerr, err_io)
            }
            if ferr != err_io and fw.n < 0 {
                t.errorf("test %d, mismatching Flush error: got %v, want %v", i, ferr, err_io)
            }
            if fw.n >= 0 {
                return
            }
            i += 1
        }
    }
}

export function test_writer_persistent_flush_error(mutable t: &testing::T) {
    let (mutable zw, err) = new_writer(&FailWriter { n: 0 }, DEFAULT_COMPRESSION)
    if err != nil {
        t.fatalf("NewWriter: %v", err)
    }
    let flush_err = zw.flush()
    let close_err = zw.close()
    let (_, write_err) = zw.write("Test" as [byte])
    check_errors([close_err, flush_err, write_err], err_io, t)
}

export function test_writer_persistent_close_error(mutable t: &testing::T) {
    let (mutable zw, mutable err) = new_writer(&FailWriter { n: 0 }, DEFAULT_COMPRESSION)
    if err != nil {
        t.fatalf("NewWriter: %v", err)
    }
    let close_err = zw.close()
    let mutable flush_err = zw.flush()
    let (_, mutable write_err) = zw.write("Test" as [byte])
    check_errors([close_err, flush_err, write_err], err_io, t)
    let mutable b = bytes::Buffer {}
    zw.reset(&b)
    err = zw.close()
    if err != nil {
        t.fatalf("First call to close returned error: %s", err)
    }
    err = zw.close()
    if err != nil {
        t.fatalf("Second call to close returned error: %s", err)
    }
    flush_err = zw.flush()
    (_, write_err) = zw.write("Test" as [byte])
    check_errors([flush_err, write_err], err_writer_closed, t)
}

function check_errors(got: [Error], want: Error, mutable t: &testing::T) {
    t.helper()
    for err in got {
        if err != want {
            t.errorf("Error doesn't match\nWant: %s\nGot: %s", want, got)
        }
    }
}

export function test_best_speed_match(mutable t: &testing::T) {
    t.parallel()
    let cases: [struct { previous: [byte], current: [byte], t: integer, s: integer, want: int32 }] = [struct { previous: [byte], current: [byte], t: integer, s: integer, want: int32 } {
        previous: [0, 0, 0, 1, 2],
        current: [3, 4, 5, 0, 1, 2, 3, 4, 5],
        t: -3,
        s: 3,
        want: 6,
    }, struct { previous: [byte], current: [byte], t: integer, s: integer, want: int32 } {
        previous: [0, 0, 0, 1, 2],
        current: [2, 4, 5, 0, 1, 2, 3, 4, 5],
        t: -3,
        s: 3,
        want: 3,
    }, struct { previous: [byte], current: [byte], t: integer, s: integer, want: int32 } {
        previous: [0, 0, 0, 1, 1],
        current: [3, 4, 5, 0, 1, 2, 3, 4, 5],
        t: -3,
        s: 3,
        want: 2,
    }, struct { previous: [byte], current: [byte], t: integer, s: integer, want: int32 } {
        previous: [0, 0, 0, 1, 2],
        current: [2, 2, 2, 2, 1, 2, 3, 4, 5],
        t: -1,
        s: 0,
        want: 4,
    }, struct { previous: [byte], current: [byte], t: integer, s: integer, want: int32 } {
        previous: [0, 0, 0, 1, 2, 3, 4, 5, 2, 2],
        current: [2, 2, 2, 2, 1, 2, 3, 4, 5],
        t: -7,
        s: 4,
        want: 5,
    }, struct { previous: [byte], current: [byte], t: integer, s: integer, want: int32 } {
        previous: [9, 9, 9, 9, 9],
        current: [2, 2, 2, 2, 1, 2, 3, 4, 5],
        t: -1,
        s: 0,
        want: 0,
    }, struct { previous: [byte], current: [byte], t: integer, s: integer, want: int32 } {
        previous: [9, 9, 9, 9, 9],
        current: [9, 2, 2, 2, 1, 2, 3, 4, 5],
        t: 0,
        s: 1,
        want: 0,
    }, struct { previous: [byte], current: [byte], t: integer, s: integer, want: int32 } {
        previous: ([byte])::with_length(0),
        current: [2, 2, 2, 2, 1, 2, 3, 4, 5],
        t: 0,
        s: 1,
        want: 3,
    }, struct { previous: [byte], current: [byte], t: integer, s: integer, want: int32 } {
        previous: [3, 4, 5],
        current: [3, 4, 5],
        t: -3,
        s: 0,
        want: 3,
    }, struct { previous: [byte], current: [byte], t: integer, s: integer, want: int32 } {
        previous: ([byte])::with_length(1000),
        current: ([byte])::with_length(1000),
        t: -1000,
        s: 0,
        want: MAX_MATCH_LENGTH - 4,
    }, struct { previous: [byte], current: [byte], t: integer, s: integer, want: int32 } {
        previous: ([byte])::with_length(200),
        current: ([byte])::with_length(500),
        t: -200,
        s: 0,
        want: MAX_MATCH_LENGTH - 4,
    }, struct { previous: [byte], current: [byte], t: integer, s: integer, want: int32 } {
        previous: ([byte])::with_length(200),
        current: ([byte])::with_length(500),
        t: 0,
        s: 1,
        want: MAX_MATCH_LENGTH - 4,
    }, struct { previous: [byte], current: [byte], t: integer, s: integer, want: int32 } {
        previous: ([byte])::with_length(MAX_MATCH_LENGTH - 4),
        current: ([byte])::with_length(500),
        t: -(MAX_MATCH_LENGTH - 4),
        s: 0,
        want: MAX_MATCH_LENGTH - 4,
    }, struct { previous: [byte], current: [byte], t: integer, s: integer, want: int32 } {
        previous: ([byte])::with_length(200),
        current: ([byte])::with_length(500),
        t: -200,
        s: 400,
        want: 100,
    }, struct { previous: [byte], current: [byte], t: integer, s: integer, want: int32 } {
        previous: ([byte])::with_length(10),
        current: ([byte])::with_length(500),
        t: 200,
        s: 400,
        want: 100,
    }]
    for (i, c) in cases {
        t.run(strconv::itoa(i), function(mutable t: &testing::T) {
            let mutable e = FastGen {}
            e.add_block(c.previous)
            e.add_block(c.current)
            let got = e.match_len_limited(c.s + c.previous.length(), c.t + c.previous.length(), e.hist)
            if got != c.want {
                t.errorf("Test %d: match length, want %d, got %d", i, c.want, got)
            }
        })
    }
}

export function test_best_speed_max_match_offset(mutable t: &testing::T) {
    t.parallel()
    const ABC = "abcdefgh"
    const XYZ = "stuvwxyz"
    const INPUT_MARGIN = 16 - 1
    for match_before in (([boolean]) { false, true }) {
        for extra in (([integer]) { 0, INPUT_MARGIN - 1, INPUT_MARGIN, INPUT_MARGIN + 1, 2 * INPUT_MARGIN }) {
            {
                let mutable offset_adj_iter_9 = -5
                while offset_adj_iter_9 <= +5 {
                    let mutable offset_adj = offset_adj_iter_9
                    let report = function(desc: string, err: Error) {
                        t.errorf("matchBefore=%t, extra=%d, offsetAdj=%d: %s%v", match_before, extra, offset_adj, desc, err)
                    }
                    let offset = MAX_MATCH_OFFSET + offset_adj
                    let src = ([byte])::with_length(offset + ABC.length() + extra)
                    src.copy_from(ABC)
                    if not match_before {
                        src[offset - XYZ.length()..].copy_from(XYZ)
                    }
                    src[offset..].copy_from(ABC)
                    let buf = &bytes::Buffer {}
                    let (mutable w, mutable err) = new_writer(buf, BEST_SPEED)
                    if err != nil {
                        report("NewWriter: ", err)
                        offset_adj_iter_9 += 1
                        continue
                    }
                    {
                        let (_, err) = w.write(src)
                        if err != nil {
                            report("Write: ", err)
                            offset_adj_iter_9 += 1
                            continue
                        }
                    }
                    {
                        let err = w.close()
                        if err != nil {
                            report("Writer.Close: ", err)
                            offset_adj_iter_9 += 1
                            continue
                        }
                    }
                    let r = new_reader(buf)
                    let (dst, _re_10_1) = io::read_all(r)
                    err = _re_10_1
                    r.close()
                    if err != nil {
                        report("ReadAll: ", err)
                        offset_adj_iter_9 += 1
                        continue
                    }
                    if not bytes::equal(dst, src) {
                        report("", fmt::errorf("bytes differ after round-tripping"))
                        offset_adj_iter_9 += 1
                        continue
                    }
                    offset_adj_iter_9 += 1
                }
            }
        }
    }
}

interface CanGetFastGen {
    private function get_fast_gen() -> &FastGen
}

export function test_best_speed_shift_offsets(mutable t: &testing::T) {
    {
        let mutable level_iter_11 = 1
        while level_iter_11 <= 6 {
            let mutable level = level_iter_11
            t.run(fmt::sprintf("level=%d", level), function(mutable t: &testing::T) {
                let enc = new_fast_enc(level)
                let mutable test_data = ([byte])::with_length(100)
                let mutable rng = rand::new(rand::new_source(0))
                for i in 0..<test_data.length() {
                    test_data[i] = rng.uint32() as byte
                }
                let val_or_len = function(val: uint16) -> uint16 {
                    if val == 0 {
                        return test_data.length() as uint16
                    }
                    return val
                }
                let mutable first_tokens = Tokens {}
                let mutable second_tokens = Tokens {}
                enc.encode(&first_tokens, test_data)
                enc.encode(&second_tokens, test_data)
                let want_first_tokens = val_or_len(first_tokens.n)
                let want_second_tokens = val_or_len(second_tokens.n)
                if want_first_tokens <= want_second_tokens {
                    t.fatalf("test needs matches between inputs to be generated, %d == %d", want_first_tokens, want_second_tokens)
                }
                let mutable fg = (assert_as<CanGetFastGen>(enc)).get_fast_gen()
                fg.hist = nil
                fg.cur = BUFFER_RESET - (test_data.length() as int32)
                let mutable got_tokens = Tokens {}
                enc.encode(&got_tokens, test_data)
                let mutable got = val_or_len(got_tokens.n)
                if want_first_tokens != got {
                    t.errorf("got %d, want %d tokens", got, want_first_tokens)
                }
                let got_cur = (fg.cur as integer) + fg.hist.length()
                if got_cur != BUFFER_RESET {
                    t.errorf("got %d, want e.cur to be at bufferReset (%d)", got_cur, BUFFER_RESET)
                }
                got_tokens.reset()
                enc.encode(&got_tokens, test_data)
                got = val_or_len(got_tokens.n)
                if want_second_tokens != got {
                    t.errorf("got %d, want %d token", got, want_second_tokens)
                }
                if fg.cur >= BUFFER_RESET {
                    t.errorf("want e.cur to be < bufferReset (%d), got %d", BUFFER_RESET, fg.cur)
                }
                fg.cur = BUFFER_RESET
                fg.hist = nil
                got_tokens.reset()
                enc.encode(&got_tokens, test_data)
                got = val_or_len(got_tokens.n)
                if want_first_tokens != got {
                    t.errorf("got %d, want %d tokens", got, want_first_tokens)
                }
            })
            level_iter_11 += 1
        }
    }
}

export function test_max_stack_size(mutable t: &testing::T) {
    let n = debug::set_max_stack(1 << 16)
    defer debug::set_max_stack(n)
    let mutable wg = sync::WaitGroup {}
    defer wg.wait()
    let b = ([byte])::with_length(1 << 20)
    {
        let mutable level = HUFFMAN_ONLY
        while level <= BEST_COMPRESSION {
            wg.add(1)
            concurrently { function(level: integer) {
                defer wg.done()
                let (mutable zw, err) = new_writer(io::discard, level)
                if err != nil {
                    t.errorf("level %d, NewWriter() = %v, want nil", level, err)
                }
                {
                    let (n, err) = zw.write(b)
                    if n != b.length() or err != nil {
                        t.errorf("level %d, Write() = (%d, %v), want (%d, nil)", level, n, err, b.length())
                    }
                }
                {
                    let err = zw.close()
                    if err != nil {
                        t.errorf("level %d, Close() = %v, want nil", level, err)
                    }
                }
                zw.reset(io::discard)
            }(level) }
            level += 1
        }
    }
}
