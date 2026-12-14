// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/compress/lzw/writer_test.go
module lzw

import bytes
import fmt
import internal.testenv
import io
import math
import os
import runtime
import testing

let filenames = ["../testdata/gettysburg.txt", "../testdata/e.txt", "../testdata/pi.txt"]

// test_file tests that compressing and then decompressing the given file with
// the given options yields equivalent bytes to the original file.
function test_file(mutable t: &testing::T, fn: string, order: Order, lit_width: integer) {
    let (mutable golden, mutable err) = os::open(fn)
    if err != nil {
        t.common.errorf("%s (order=%d litWidth=%d): %v", fn, order, lit_width, err)
        return
    }
    defer golden.close()
    let mutable raw: &os::File = nil
    (raw, err) = os::open(fn)
    if err != nil {
        t.common.errorf("%s (order=%d litWidth=%d): %v", fn, order, lit_width, err)
        return
    }
    let (mutable piper, mutable pipew) = io::pipe()
    defer piper.close()
    concurrently { function() {
        defer raw.close()
        defer pipew.close()
        let lzww = new_writer(pipew, order, lit_width)
        defer lzww.close()
        let b: [byte; 4096] = ([byte; 4096])::zero()
        loop {
            let (n, err0) = raw.read(b[..])
            if err0 != nil and err0 != io::eof {
                t.common.errorf("%s (order=%d litWidth=%d): %v", fn, order, lit_width, err0)
                return
            }
            let (_, err1) = lzww.write(b[..<n])
            if err1 != nil {
                t.common.errorf("%s (order=%d litWidth=%d): %v", fn, order, lit_width, err1)
                return
            }
            if err0 == io::eof {
                break
            }
        }
    }() }
    let lzwr = new_reader(piper, order, lit_width)
    defer lzwr.close()
    let (b0, err0) = io::read_all(golden)
    let (b1, err1) = io::read_all(lzwr)
    if err0 != nil {
        t.common.errorf("%s (order=%d litWidth=%d): %v", fn, order, lit_width, err0)
        return
    }
    if err1 != nil {
        t.common.errorf("%s (order=%d litWidth=%d): %v", fn, order, lit_width, err1)
        return
    }
    if b1.length() != b0.length() {
        t.common.errorf("%s (order=%d litWidth=%d): length mismatch %d != %d", fn, order, lit_width, b1.length(), b0.length())
        return
    }
    {
        let mutable i = 0
        while i < b0.length() {
            if b1[i] != b0[i] {
                t.common.errorf("%s (order=%d litWidth=%d): mismatch at %d, 0x%02x != 0x%02x\n", fn, order, lit_width, i, b1[i], b0[i])
                return
            }
            i += 1
        }
    }
}

export function test_writer(t: &testing::T) {
    for filename in filenames {
        for order in [LSB, MSB] {
            {
                let mutable lit_width = 6
                while lit_width <= 8 {
                    if filename == "../testdata/gettysburg.txt" and lit_width == 6 {
                        lit_width += 1
                        continue
                    }
                    test_file(t, filename, order, lit_width)
                    lit_width += 1
                }
            }
        }
        if testing::short() and testenv::builder() == "" {
            break
        }
    }
}

export function test_writer_reset(mutable t: &testing::T) {
    for order in [LSB, MSB] {
        t.run(fmt::sprintf("Order %d", order), function(mutable t: &testing::T) {
            {
                let mutable lit_width = 6
                while lit_width <= 8 {
                    t.run(fmt::sprintf("LitWidth %d", lit_width), function(mutable t: &testing::T) {
                        let mutable data: [byte] = nil
                        if lit_width == 6 {
                            data = [1, 2, 3]
                        } else {
                            data = "lorem ipsum dolor sit amet" as [byte]
                        }
                        let mutable buf = bytes::Buffer {}
                        let w = new_writer(&buf, order, lit_width)
                        {
                            let (_, err) = w.write(data)
                            if err != nil {
                                t.common.errorf("write: %v: %v", data as string, err)
                            }
                        }
                        {
                            let err = w.close()
                            if err != nil {
                                t.common.errorf("close: %v", err)
                            }
                        }
                        let b1 = buf.bytes()
                        buf.reset()
                        (assert_as<&Writer>(w)).reset(&buf, order, lit_width)
                        {
                            let (_, err) = w.write(data)
                            if err != nil {
                                t.common.errorf("write: %v: %v", data as string, err)
                            }
                        }
                        {
                            let err = w.close()
                            if err != nil {
                                t.common.errorf("close: %v", err)
                            }
                        }
                        let b2 = buf.bytes()
                        if not bytes::equal(b1, b2) {
                            t.common.errorf("bytes written were not same")
                        }
                    })
                    lit_width += 1
                }
            }
        })
    }
}

export function test_writer_return_values(mutable t: &testing::T) {
    let w = new_writer(io::discard, LSB, 8)
    let (n, err) = w.write("asdf" as [byte])
    if n != 4 or err != nil {
        t.common.errorf("got %d, %v, want 4, nil", n, err)
    }
}

export function test_small_lit_width(mutable t: &testing::T) {
    let w = new_writer(io::discard, LSB, 2)
    {
        let (_, err) = w.write([0x03])
        if err != nil {
            t.common.fatalf("write a byte < 1<<2: %v", err)
        }
    }
    {
        let (_, err) = w.write([0x04])
        if err == nil {
            t.common.fatal("write a byte >= 1<<2: got nil error, want non-nil")
        }
    }
}

export function test_starts_with_clear_code(mutable t: &testing::T) {
    for empty in [false, true] {
        let mutable buf = bytes::Buffer {}
        let w = new_writer(&buf, LSB, 7)
        if not empty {
            w.write("Hi" as [byte])
        }
        w.close()
        let got = buf.string()
        let mutable want = "\x80\x81"
        if not empty {
            want = "\x80Hi\x81"
        }
        if got != want {
            t.common.errorf("empty=%t: got %q, want %q", empty, got, want)
        }
    }
}

export function benchmark_encoder(mutable b: &testing::B) {
    let (buf, err) = os::read_file("../testdata/e.txt")
    if err != nil {
        b.common.fatal(err)
    }
    if buf.length() == 0 {
        b.common.fatalf("test file has no data")
    }
    {
        let mutable e = 4
        while e <= 6 {
            let n = math::pow10(e) as integer
            let mutable buf0 = buf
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
            runtime::gc()
            b.run(fmt::sprint("1e", e), function(mutable b: &testing::B) {
                b.set_bytes(n as int64)
                {
                    let mutable i = 0
                    while i < b.n {
                        let w = new_writer(io::discard, LSB, 8)
                        w.write(buf1)
                        w.close()
                        i += 1
                    }
                }
            })
            b.run(fmt::sprint("1e-Reuse", e), function(mutable b: &testing::B) {
                b.set_bytes(n as int64)
                let w = new_writer(io::discard, LSB, 8)
                {
                    let mutable i = 0
                    while i < b.n {
                        w.write(buf1)
                        w.close()
                        (assert_as<&Writer>(w)).reset(io::discard, LSB, 8)
                        i += 1
                    }
                }
            })
            e += 1
        }
    }
}
