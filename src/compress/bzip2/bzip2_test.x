// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/compress/bzip2/bzip2_test.go
module bzip2

import bytes
import encoding.hex
import fmt
import internal.obscuretestdata
import io
import os
import strings
import testing

function must_decode_hex(s: string) -> [byte] {
    let (b, err) = hex::decode_string(s)
    if err != nil {
        panic(err)
    }
    return b
}

function must_load_file(f: string) -> [byte] {
    if strings::has_suffix(f, ".base64") {
        let (b, err) = obscuretestdata::read_file(f)
        if err != nil {
            panic(fmt::sprintf("obscuretestdata.ReadFile(%s): %v", f, err))
        }
        return b
    }
    let (b, err) = os::read_file(f)
    if err != nil {
        panic(err)
    }
    return b
}

function trim(b: [byte]) -> string {
    const LIMIT = 1024
    if b.length() < LIMIT {
        return fmt::sprintf("%q", b)
    }
    return fmt::sprintf("%q...", b[..<LIMIT])
}

export function test_reader(mutable t: &testing::T) {
    let vectors: [struct { desc: string, input: [byte], output: [byte], fail: boolean }] = [struct { desc: string, input: [byte], output: [byte], fail: boolean } { desc: "hello world", input: must_decode_hex("" + "425a68393141592653594eece83600000251800010400006449080200031064c" + "4101a7a9a580bb9431f8bb9229c28482776741b0"), output: "hello world\n" as [byte] }, struct { desc: string, input: [byte], output: [byte], fail: boolean } { desc: "concatenated files", input: must_decode_hex("" + "425a68393141592653594eece83600000251800010400006449080200031064c" + "4101a7a9a580bb9431f8bb9229c28482776741b0425a68393141592653594eec" + "e83600000251800010400006449080200031064c4101a7a9a580bb9431f8bb92" + "29c28482776741b0"), output: "hello world\nhello world\n" as [byte] }, struct { desc: string, input: [byte], output: [byte], fail: boolean } { desc: "32B zeros", input: must_decode_hex("" + "425a6839314159265359b5aa5098000000600040000004200021008283177245" + "385090b5aa5098"), output: ([byte])::with_length(32) }, struct { desc: string, input: [byte], output: [byte], fail: boolean } { desc: "1MiB zeros", input: must_decode_hex("" + "425a683931415926535938571ce50008084000c0040008200030cc0529a60806" + "c4201e2ee48a70a12070ae39ca"), output: ([byte])::with_length(1 << 20) }, struct { desc: string, input: [byte], output: [byte], fail: boolean } { desc: "random data", input: must_load_file("testdata/pass-random1.bz2"), output: must_load_file("testdata/pass-random1.bin") }, struct { desc: string, input: [byte], output: [byte], fail: boolean } { desc: "random data - full symbol range", input: must_load_file("testdata/pass-random2.bz2"), output: must_load_file("testdata/pass-random2.bin") }, struct { desc: string, input: [byte], output: [byte], fail: boolean } { desc: "random data - uses RLE1 stage", input: must_decode_hex("" + "425a6839314159265359d992d0f60000137dfe84020310091c1e280e100e0428" + "01099210094806c0110002e70806402000546034000034000000f28300000320" + "00d3403264049270eb7a9280d308ca06ad28f6981bee1bf8160727c7364510d7" + "3a1e123083421b63f031f63993a0f40051fbf177245385090d992d0f60"), output: must_decode_hex("" + "92d5652616ac444a4a04af1a8a3964aca0450d43d6cf233bd03233f4ba92f871" + "9e6c2a2bd4f5f88db07ecd0da3a33b263483db9b2c158786ad6363be35d17335" + "ba") }, struct { desc: string, input: [byte], output: [byte], fail: boolean } { desc: "1MiB sawtooth", input: must_load_file("testdata/pass-sawtooth.bz2"), output: function() -> [byte] {
        let mutable b = ([byte])::with_length(1 << 20)
        for i in 0..<b.length() {
            b[i] = i as byte
        }
        return b
    }() }, struct { desc: string, input: [byte], output: [byte], fail: boolean } { desc: "RLE2 buffer overrun - issue 5747", input: must_load_file("testdata/fail-issue5747.bz2.base64"), fail: true }, struct { desc: string, input: [byte], output: [byte], fail: boolean } { desc: "out-of-range selector - issue 8363", input: must_decode_hex("" + "425a68393141592653594eece83600000251800010400006449080200031064c" + "4101a7a9a580bb943117724538509000000000"), fail: true }, struct { desc: string, input: [byte], output: [byte], fail: boolean } { desc: "bad block size - issue 13941", input: must_decode_hex("" + "425a683131415926535936dc55330063ffc0006000200020a40830008b0008b8" + "bb9229c28481b6e2a998"), fail: true }, struct { desc: string, input: [byte], output: [byte], fail: boolean } { desc: "bad huffman delta", input: must_decode_hex("" + "425a6836314159265359b1f7404b000000400040002000217d184682ee48a70a" + "12163ee80960"), fail: true }]
    for (i, v) in vectors {
        let rd = new_reader(bytes::new_reader(v.input))
        let (buf, err) = io::read_all(rd)
        {
            let fail = (err != nil) as boolean
            if fail != v.fail {
                if fail {
                    t.common.errorf("test %d (%s), unexpected failure: %v", i, v.desc, err)
                } else {
                    t.common.errorf("test %d (%s), unexpected success", i, v.desc)
                }
            }
        }
        if not v.fail and not bytes::equal(buf, v.output) {
            t.common.errorf("test %d (%s), output mismatch:\ngot  %s\nwant %s", i, v.desc, trim(buf), trim(v.output))
        }
    }
}

export function test_bit_reader(mutable t: &testing::T) {
    let vectors: [struct { nbits: uint, value: integer, fail: boolean }] = [
        struct { nbits: uint, value: integer, fail: boolean } { nbits: 1, value: 1 },
        struct { nbits: uint, value: integer, fail: boolean } { nbits: 1, value: 0 },
        struct { nbits: uint, value: integer, fail: boolean } { nbits: 1, value: 1 },
        struct { nbits: uint, value: integer, fail: boolean } { nbits: 5, value: 11 },
        struct { nbits: uint, value: integer, fail: boolean } { nbits: 32, value: 0x12345678 },
        struct { nbits: uint, value: integer, fail: boolean } { nbits: 15, value: 14495 },
        struct { nbits: uint, value: integer, fail: boolean } { nbits: 3, value: 6 },
        struct { nbits: uint, value: integer, fail: boolean } { nbits: 6, value: 13 },
        struct { nbits: uint, value: integer, fail: boolean } { nbits: 1, fail: true }
    ]
    let rd = bytes::new_reader([0xab, 0x12, 0x34, 0x56, 0x78, 0x71, 0x3f, 0x8d])
    let mutable br = new_bit_reader(rd)
    for (i, v) in vectors {
        let val = br.read_bits(v.nbits)
        {
            let fail = (br.err_field != nil) as boolean
            if fail != v.fail {
                if fail {
                    t.common.errorf("test %d, unexpected failure: ReadBits(%d) = %v", i, v.nbits, br.err_field)
                } else {
                    t.common.errorf("test %d, unexpected success: ReadBits(%d) = nil", i, v.nbits)
                }
            }
        }
        if not v.fail and val != v.value {
            t.common.errorf("test %d, mismatching value: ReadBits(%d) = %d, want %d", i, v.nbits, val, v.value)
        }
    }
}

export function test_mtf(mutable t: &testing::T) {
    let vectors: [struct { idx: integer, sym: uint8 }] = [
        struct { idx: integer, sym: byte } { idx: 1, sym: 1 },
        struct { idx: integer, sym: byte } { idx: 0, sym: 1 },
        struct { idx: integer, sym: byte } { idx: 1, sym: 0 },
        struct { idx: integer, sym: byte } { idx: 4, sym: 4 },
        struct { idx: integer, sym: byte } { idx: 1, sym: 0 }
    ]
    let mtf = new_mtf_decoder_with_range(5)
    for (i, v) in vectors {
        let sym = mtf.decode(v.idx)
        t.common.log(mtf)
        if sym != v.sym {
            t.common.errorf("test %d, symbol mismatch: Decode(%d) = %d, want %d", i, v.idx, sym, v.sym)
        }
    }
}

export function test_zero_read(mutable t: &testing::T) {
    let b = must_decode_hex("425a6839314159265359b5aa5098000000600040000004200021008283177245385090b5aa5098")
    let r = new_reader(bytes::new_reader(b))
    {
        let (n, err) = r.read(nil)
        if n != 0 or err != nil {
            t.common.errorf("Read(nil) = (%d, %v), want (0, nil)", n, err)
        }
    }
}

let digits = must_load_file("testdata/e.txt.bz2")

let newton = must_load_file("testdata/Isaac.Newton-Opticks.txt.bz2")

let random = must_load_file("testdata/random.data.bz2")

function benchmark_decode(mutable b: &testing::B, compressed: [byte]) {
    let (uncompressed_size, err) = io::copy(io::discard, new_reader(bytes::new_reader(compressed)))
    if err != nil {
        b.common.fatal(err)
    }
    b.set_bytes(uncompressed_size)
    b.report_allocs()
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            let r = bytes::new_reader(compressed)
            io::copy(io::discard, new_reader(r))
            i += 1
        }
    }
}

export function benchmark_decode_digits(b: &testing::B) {
    benchmark_decode(b, digits)
}

export function benchmark_decode_newton(b: &testing::B) {
    benchmark_decode(b, newton)
}

export function benchmark_decode_rand(b: &testing::B) {
    benchmark_decode(b, random)
}
