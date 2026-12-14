// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/compress/lzw/reader_test.go
module lzw

import bytes
import fmt
import io
import math
import os
import runtime
import strconv
import strings
import testing

struct LzwTest {
    desc: string,
    raw: string,
    compressed: string,
    err: Error,
}

let lzw_tests: [LzwTest] = [LzwTest { desc: "empty;LSB;8", raw: "", compressed: "\x01\x01", err: nil }, LzwTest { desc: "empty;MSB;8", raw: "", compressed: "\x80\x80", err: nil }, LzwTest {
    desc: "tobe;LSB;7",
    raw: "TOBEORNOTTOBEORTOBEORNOT",
    compressed: "\x54\x4f\x42\x45\x4f\x52\x4e\x4f\x54\x82\x84\x86\x8b\x85\x87\x89\x81",
    err: nil,
}, LzwTest {
    desc: "tobe;LSB;8",
    raw: "TOBEORNOTTOBEORTOBEORNOT",
    compressed: "\x54\x9e\x08\x29\xf2\x44\x8a\x93\x27\x54\x04\x12\x34\xb8\xb0\xe0\xc1\x84\x01\x01",
    err: nil,
}, LzwTest {
    desc: "tobe;MSB;7",
    raw: "TOBEORNOTTOBEORTOBEORNOT",
    compressed: "\x54\x4f\x42\x45\x4f\x52\x4e\x4f\x54\x82\x84\x86\x8b\x85\x87\x89\x81",
    err: nil,
}, LzwTest {
    desc: "tobe;MSB;8",
    raw: "TOBEORNOTTOBEORTOBEORNOT",
    compressed: "\x2a\x13\xc8\x44\x52\x79\x48\x9c\x4f\x2a\x40\xa0\x90\x68\x5c\x16\x0f\x09\x80\x80",
    err: nil,
}, LzwTest {
    desc: "tobe-truncated;LSB;8",
    raw: "TOBEORNOTTOBEORTOBEORNOT",
    compressed: "\x54\x9e\x08\x29\xf2\x44\x8a\x93\x27\x54\x04",
    err: io::err_unexpected_eof,
}, LzwTest {
    desc: "gif;LSB;8",
    raw: "\x28\xff\xff\xff\x28\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff",
    compressed: "\x00\x51\xfc\x1b\x28\x70\xa0\xc1\x83\x01\x01",
    err: nil,
}, LzwTest { desc: "pdf;MSB;8", raw: "-----A---B", compressed: "\x80\x0b\x60\x50\x22\x0c\x0c\x85\x01", err: nil }]

export function test_reader(mutable t: &testing::T) {
    let mutable b = bytes::Buffer {}
    for tt in lzw_tests {
        let d = strings::split(tt.desc, ";")
        let mutable order: Order = 0
        when d[1] is {
            "LSB" => {
                order = LSB
            }
            "MSB" => {
                order = MSB
            }
            _ => {
                t.common.errorf("%s: bad order %q", tt.desc, d[1])
            }
        }
        let (lit_width, _) = strconv::atoi(d[2])
        let rc = new_reader(strings::new_reader(tt.compressed), order, lit_width)
        defer rc.close()
        b.reset()
        let (n, err) = io::copy(&b, rc)
        let s = b.string()
        if err != nil {
            if err != tt.err {
                t.common.errorf("%s: io.Copy: %v want %v", tt.desc, err, tt.err)
            }
            if err == io::err_unexpected_eof {
                if n == 0 or not strings::has_prefix(tt.raw, s) {
                    t.common.errorf("got %d bytes (%q), want a non-empty prefix of %q", n, s, tt.raw)
                }
            }
            continue
        }
        if s != tt.raw {
            t.common.errorf("%s: got %d-byte %q want %d-byte %q", tt.desc, n, s, tt.raw.length(), tt.raw)
        }
    }
}

export function test_reader_reset(mutable t: &testing::T) {
    let mutable b = bytes::Buffer {}
    for tt in lzw_tests {
        let d = strings::split(tt.desc, ";")
        let mutable order: Order = 0
        when d[1] is {
            "LSB" => {
                order = LSB
            }
            "MSB" => {
                order = MSB
            }
            _ => {
                t.common.errorf("%s: bad order %q", tt.desc, d[1])
            }
        }
        let (lit_width, _) = strconv::atoi(d[2])
        let rc = new_reader(strings::new_reader(tt.compressed), order, lit_width)
        defer rc.close()
        b.reset()
        let (mutable n, mutable err) = io::copy(&b, rc)
        let b1 = b.bytes()
        if err != nil {
            if err != tt.err {
                t.common.errorf("%s: io.Copy: %v want %v", tt.desc, err, tt.err)
            }
            if err == io::err_unexpected_eof {
                if n == 0 or not strings::has_prefix(tt.raw, b.string()) {
                    t.common.errorf("got %d bytes (%q), want a non-empty prefix of %q", n, b.string(), tt.raw)
                }
            }
            continue
        }
        b.reset()
        (assert_as<&Reader>(rc)).reset(strings::new_reader(tt.compressed), order, lit_width)
        (n, err) = io::copy(&b, rc)
        let b2 = b.bytes()
        if err != nil {
            t.common.errorf("%s: io.Copy: %v want %v", tt.desc, err, nil)
            continue
        }
        if not bytes::equal(b1, b2) {
            t.common.errorf("bytes read were not the same")
        }
    }
}

struct DevZero {}

export function (DevZero).read(p: [byte]) -> (integer, Error) {
    p.clear()
    return (p.length(), nil)
}

export function test_hi_code_does_not_overflow(mutable t: &testing::T) {
    let r = new_reader(DevZero {}, LSB, 8)
    let d = assert_as<&Reader>(r)
    let buf = ([byte])::with_length(1024)
    let mutable old_hi = 0 as uint16
    {
        let mutable i = 0
        while i < 100 {
            {
                let (_, err) = io::read_full(r, buf)
                if err != nil {
                    t.common.fatalf("i=%d: %v", i, err)
                }
            }
            if d.hi < old_hi {
                t.common.fatalf("i=%d: hi=%d decreased from previous value %d", i, d.hi, old_hi)
            }
            old_hi = d.hi
            i += 1
        }
    }
}

// test_no_longer_saving_prior_expansions tests the decoder state when codes other
// than clear codes continue to be seen after decoder.hi and decoder.width
// reach their maximum values (4095 and 12), i.e. after we no longer save prior
// expansions. In particular, it tests seeing the highest possible code, 4095.
export function test_no_longer_saving_prior_expansions(mutable t: &testing::T) {
    let iterations: [struct { width: integer, n: integer }] = [struct { width: integer, n: integer } { width: 9, n: 512 - 257 }, struct { width: integer, n: integer } { width: 10, n: 1024 - 512 }, struct { width: integer, n: integer } { width: 11, n: 2048 - 1024 }, struct { width: integer, n: integer } { width: 12, n: 4096 - 2048 }]
    let mutable n_codes = 0
    let mutable n_bits = 0
    for e in iterations {
        n_codes += e.n
        n_bits += e.n * e.width
    }
    if n_codes != 3839 {
        t.common.fatalf("nCodes: got %v, want %v", n_codes, 3839)
    }
    if n_bits != 43255 {
        t.common.fatalf("nBits: got %v, want %v", n_bits, 43255)
    }
    let mutable in = ([byte])::with_length(5406)
    in = in.appending_all([0x80, 0xff, 0x0f, 0x08])
    let r = new_reader(bytes::new_reader(in), LSB, 8)
    let (n_decoded, err) = io::copy(io::discard, r)
    if err != nil {
        t.common.fatalf("Copy: %v", err)
    }
    if n_decoded != (n_codes + 2) as int64 {
        t.common.fatalf("nDecoded: got %v, want %v", n_decoded, n_codes + 2)
    }
}

export function benchmark_decoder(mutable b: &testing::B) {
    let (buf, err) = os::read_file("../testdata/e.txt")
    if err != nil {
        b.common.fatal(err)
    }
    if buf.length() == 0 {
        b.common.fatalf("test file has no data")
    }
    let get_input_buf = function(mutable buf: [byte], n: integer) -> [byte] {
        let mutable compressed = &bytes::Buffer {}
        let w = new_writer(compressed, LSB, 8)
        {
            let mutable i = 0
            while i < n {
                if buf.length() > n - i {
                    buf = buf[..<n - i]
                }
                w.write(buf)
                i += buf.length()
            }
        }
        w.close()
        return compressed.bytes()
    }
    {
        let mutable e = 4
        while e <= 6 {
            let n = math::pow10(e) as integer
            b.run(fmt::sprint("1e", e), function(mutable b: &testing::B) {
                b.stop_timer()
                b.set_bytes(n as int64)
                let buf1 = get_input_buf(buf, n)
                runtime::gc()
                b.start_timer()
                {
                    let mutable i = 0
                    while i < b.n {
                        io::copy(io::discard, new_reader(bytes::new_reader(buf1), LSB, 8))
                        i += 1
                    }
                }
            })
            b.run(fmt::sprint("1e-Reuse", e), function(mutable b: &testing::B) {
                b.stop_timer()
                b.set_bytes(n as int64)
                let buf1 = get_input_buf(buf, n)
                runtime::gc()
                b.start_timer()
                let r = new_reader(bytes::new_reader(buf1), LSB, 8)
                {
                    let mutable i = 0
                    while i < b.n {
                        io::copy(io::discard, r)
                        r.close()
                        (assert_as<&Reader>(r)).reset(bytes::new_reader(buf1), LSB, 8)
                        i += 1
                    }
                }
            })
            e += 1
        }
    }
}
