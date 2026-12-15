// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/crypto/sha3/sha3_test.x
module sha3_test

import bytes
import crypto.internal.cryptotest
import crypto.sha3 as .
import encoding.hex
import hash
import io
import math.rand
import strings
import testing
import crypto.sha3 as sha3_pkg

const TEST_STRING = "brekeccakkeccak koax koax"

// test_digests contains functions returning hash.Hash instances
// with output-length equal to the KAT length for SHA-3, Keccak
// and SHAKE instances.
let test_digests: {string: () -> &SHA3} = {
    "SHA3-224": new224,
    "SHA3-256": new256,
    "SHA3-384": new384,
    "SHA3-512": new512,
    "SHA3-Zero": function() -> &SHA3 {
        return &SHA3 {}
    },
}

// test_shakes contains functions that return *sha3.SHAKE instances for
// with output-length equal to the KAT length.
let test_shakes: {string: struct { constructor: ([byte], [byte]) -> &SHAKE, def_algo_name: string, def_custom_str: string }} = {
    "SHAKE128": struct { constructor: ([byte], [byte]) -> &sha3_pkg::SHAKE, def_algo_name: string, def_custom_str: string } { constructor: new_cshake128, def_algo_name: "", def_custom_str: "" },
    "SHAKE256": struct { constructor: ([byte], [byte]) -> &sha3_pkg::SHAKE, def_algo_name: string, def_custom_str: string } { constructor: new_cshake256, def_algo_name: "", def_custom_str: "" },
    "cSHAKE128": struct { constructor: ([byte], [byte]) -> &sha3_pkg::SHAKE, def_algo_name: string, def_custom_str: string } { constructor: new_cshake128, def_algo_name: "CSHAKE128", def_custom_str: "CustomString" },
    "cSHAKE256": struct { constructor: ([byte], [byte]) -> &sha3_pkg::SHAKE, def_algo_name: string, def_custom_str: string } { constructor: new_cshake256, def_algo_name: "CSHAKE256", def_custom_str: "CustomString" },
    "SHAKE-Zero": struct { constructor: ([byte], [byte]) -> &sha3_pkg::SHAKE, def_algo_name: string, def_custom_str: string } { constructor: function(n: [byte], s: [byte]) -> &SHAKE {
        return &SHAKE {}
    }, def_algo_name: "", def_custom_str: "" },
}

export function test_sha3_hash(t: &testing::T) {
    cryptotest::test_all_implementations(t, "sha3", function(mutable t: &testing::T) {
        for (name, f) in test_digests {
            t.run(name, function(t: &testing::T) {
                cryptotest::test_hash(t, function() -> hash::Hash {
                    return f()
                })
            })
        }
    })
}

// test_unaligned_write tests that writing data in an arbitrary pattern with
// small input buffers.
export function test_unaligned_write(t: &testing::T) {
    cryptotest::test_all_implementations(t, "sha3", test_unaligned_write_inner)
}

function test_unaligned_write_inner(mutable t: &testing::T) {
    let buf = sequential_bytes(0x10000)
    for (alg, df) in test_digests {
        let mutable d = df()
        d.reset()
        d.write(buf)
        let want = d.sum(nil)
        d.reset()
        {
            let mutable i = 0
            while i < buf.length() {
                let offsets = ([integer; 17]) { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 1 }
                for j in offsets {
                    {
                        let v = buf.length() - i
                        if v < j {
                            j = v
                        }
                    }
                    d.write(buf[i..<i + j])
                    i += j
                }
            }
        }
        let got = d.sum(nil)
        if not bytes::equal(got, want) {
            t.errorf("Unaligned writes, alg=%s\ngot %q, want %q", alg, got, want)
        }
    }
    for (alg, df) in test_shakes {
        let want = ([byte])::with_length(16)
        let got = ([byte])::with_length(16)
        let mutable d = df.constructor(df.def_algo_name as [byte], df.def_custom_str as [byte])
        d.reset()
        d.write(buf)
        d.read(want)
        d.reset()
        {
            let mutable i = 0
            while i < buf.length() {
                let offsets = ([integer; 17]) { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 1 }
                for j in offsets {
                    {
                        let v = buf.length() - i
                        if v < j {
                            j = v
                        }
                    }
                    d.write(buf[i..<i + j])
                    i += j
                }
            }
        }
        d.read(got)
        if not bytes::equal(got, want) {
            t.errorf("Unaligned writes, alg=%s\ngot %q, want %q", alg, got, want)
        }
    }
}

// test_append checks that appending works when reallocation is necessary.
export function test_append(t: &testing::T) {
    cryptotest::test_all_implementations(t, "sha3", test_append_inner)
}

function test_append_inner(mutable t: &testing::T) {
    let mutable d = new224()
    {
        let mutable capacity = 2
        while capacity <= 66 {
            let mutable buf = ([byte])::with_length_and_capacity(2, capacity)
            d.reset()
            d.write([0xcc])
            buf = d.sum(buf)
            let expected = "0000DF70ADC49B2E76EEE3A6931B93FA41841C3AF2CDF5B32A18B5478C39"
            {
                let got = strings::to_upper(hex::encode_to_string(buf))
                if got != expected {
                    t.errorf("got %s, want %s", got, expected)
                }
            }
            capacity += 64
        }
    }
}

// test_append_no_realloc tests that appending works when no reallocation is necessary.
export function test_append_no_realloc(t: &testing::T) {
    cryptotest::test_all_implementations(t, "sha3", test_append_no_realloc_inner)
}

function test_append_no_realloc_inner(mutable t: &testing::T) {
    let mutable buf = ([byte])::with_length_and_capacity(1, 200)
    let mutable d = new224()
    d.write([0xcc])
    buf = d.sum(buf)
    let expected = "00DF70ADC49B2E76EEE3A6931B93FA41841C3AF2CDF5B32A18B5478C39"
    {
        let got = strings::to_upper(hex::encode_to_string(buf))
        if got != expected {
            t.errorf("got %s, want %s", got, expected)
        }
    }
}

// test_squeezing checks that squeezing the full output a single time produces
// the same output as repeatedly squeezing the instance.
export function test_squeezing(t: &testing::T) {
    cryptotest::test_all_implementations(t, "sha3", test_squeezing_inner)
}

function test_squeezing_inner(mutable t: &testing::T) {
    for (algo, v) in test_shakes {
        let mutable d0 = v.constructor(v.def_algo_name as [byte], v.def_custom_str as [byte])
        d0.write(TEST_STRING as [byte])
        let ref = ([byte])::with_length(32)
        d0.read(ref)
        let mutable d1 = v.constructor(v.def_algo_name as [byte], v.def_custom_str as [byte])
        d1.write(TEST_STRING as [byte])
        let mutable multiple: [byte] = nil
        for _ in 0..<ref.length() {
            d1.read(([byte])::with_length(0))
            let one = ([byte])::with_length(1)
            d1.read(one)
            multiple = multiple.extend(one)
        }
        if not bytes::equal(ref, multiple) {
            t.errorf("%s: squeezing %d bytes one at a time failed", algo, ref.length())
        }
    }
}

// sequential_bytes produces a buffer of size consecutive bytes 0x00, 0x01, ..., used for testing.
// The alignment of each slice is intentionally randomized to detect alignment
// issues in the implementation. See https://golang.org/issue/37644.
// Ideally, the compiler should fuzz the alignment itself.
// (See https://golang.org/issue/35128.)
function sequential_bytes(size: integer) -> [byte] {
    let alignment_offset = rand::intn(8)
    let mutable result = ([byte])::with_length(size + alignment_offset)[alignment_offset..]
    for i in 0..<result.length() {
        result[i] = i as byte
    }
    return result
}

export function test_reset(t: &testing::T) {
    cryptotest::test_all_implementations(t, "sha3", test_reset_inner)
}

function test_reset_inner(mutable t: &testing::T) {
    let out1 = ([byte])::with_length(32)
    let out2 = ([byte])::with_length(32)
    for v in test_shakes.values() {
        let mutable c = v.constructor(nil, [0x99, 0x98])
        c.write(sequential_bytes(0x100))
        c.read(out1)
        c.reset()
        c.write(sequential_bytes(0x100))
        c.read(out2)
        if not bytes::equal(out1, out2) {
            t.error("\nExpected:\n", out1, "\ngot:\n", out2)
        }
    }
}

let mutable sink_sha3: byte

export function test_allocations(mutable t: &testing::T) {
    cryptotest::skip_test_allocations(t)
    t.run("New", function(mutable t: &testing::T) {
        {
            let allocs = testing::allocs_per_run(10, function() {
                let mutable h = new256()
                let b = "ABC" as [byte]
                h.write(b)
                let mutable out = ([byte])::with_capacity(32)
                out = h.sum(out)
                sink_sha3 ^= out[0]
            })
            if allocs > 0 {
                t.errorf("expected zero allocations, got %0.1f", allocs)
            }
        }
    })
    t.run("NewSHAKE", function(mutable t: &testing::T) {
        {
            let allocs = testing::allocs_per_run(10, function() {
                let mutable h = new_shake128()
                let b = "ABC" as [byte]
                h.write(b)
                let out = ([byte])::with_length(32)
                h.read(out)
                sink_sha3 ^= out[0]
            })
            if allocs > 0 {
                t.errorf("expected zero allocations, got %0.1f", allocs)
            }
        }
    })
    t.run("Sum", function(mutable t: &testing::T) {
        {
            let allocs = testing::allocs_per_run(10, function() {
                let b = "ABC" as [byte]
                let out = sum256(b)
                sink_sha3 ^= out[0]
            })
            if allocs > 0 {
                t.errorf("expected zero allocations, got %0.1f", allocs)
            }
        }
    })
    t.run("SumSHAKE", function(mutable t: &testing::T) {
        {
            let allocs = testing::allocs_per_run(10, function() {
                let b = "ABC" as [byte]
                let out = sum_shake128(b, 10)
                sink_sha3 ^= out[0]
            })
            if allocs > 0 {
                t.errorf("expected zero allocations, got %0.1f", allocs)
            }
        }
    })
}

export function test_cshake_accumulated(t: &testing::T) {
    cryptotest::test_all_implementations(t, "sha3", function(mutable t: &testing::T) {
        t.run("cSHAKE128", function(t: &testing::T) {
            test_cshake_accumulated_inner(t, new_cshake128, (1600 - 256) / 8, "bb14f8657c6ec5403d0b0e2ef3d3393497e9d3b1a9a9e8e6c81dbaa5fd809252")
        })
        t.run("cSHAKE256", function(t: &testing::T) {
            test_cshake_accumulated_inner(t, new_cshake256, (1600 - 512) / 8, "0baaf9250c6e25f0c14ea5c7f9bfde54c8a922c8276437db28f3895bdf6eeeef")
        })
    })
}

function test_cshake_accumulated_inner(mutable t: &testing::T, new_cshake: ([byte], [byte]) -> &SHAKE, rate: int64, exp: string) {
    let mutable rnd = new_cshake(nil, nil)
    let mutable acc = new_cshake(nil, nil)
    {
        let mutable n = 0
        while n < 200 {
            let n_1 = ([byte])::with_length(n)
            rnd.read(n_1)
            {
                let mutable s = 0
                while s < 200 {
                    let s_1 = ([byte])::with_length(s)
                    rnd.read(s_1)
                    let mutable c = new_cshake(n_1, s_1)
                    io::copy_n(c, rnd, 100)
                    io::copy_n(acc, c, 200)
                    c.reset()
                    io::copy_n(c, rnd, rate)
                    io::copy_n(acc, c, 200)
                    c.reset()
                    io::copy_n(c, rnd, 200)
                    io::copy_n(acc, c, 200)
                    s += 1
                }
            }
            n += 1
        }
    }
    let out = ([byte])::with_length(32)
    acc.read(out)
    {
        let got = hex::encode_to_string(out)
        if got != exp {
            t.errorf("got %s, want %s", got, exp)
        }
    }
}

export function test_cshake_large_s(t: &testing::T) {
    cryptotest::test_all_implementations(t, "sha3", test_cshake_large_s_inner)
}

function test_cshake_large_s_inner(mutable t: &testing::T) {
    if testing::short() {
        t.skip("skipping test in short mode.")
    }
    // See https://go.dev/issue/66232.
    const S = (1 << 32) / 8 + 1000
    let s = ([byte])::with_length(S)
    let mutable rnd = new_shake128()
    rnd.read(s)
    let mutable c = new_cshake128(nil, s)
    io::copy_n(c, rnd, 1000)
    let out = ([byte])::with_length(32)
    c.read(out)
    let exp = "2cb9f237767e98f2614b8779cf096a52da9b3a849280bbddec820771ae529cf0"
    {
        let got = hex::encode_to_string(out)
        if got != exp {
            t.errorf("got %s, want %s", got, exp)
        }
    }
}

export function test_marshal_unmarshal(t: &testing::T) {
    cryptotest::test_all_implementations(t, "sha3", function(mutable t: &testing::T) {
        t.run("SHA3-224", function(t: &testing::T) {
            test_marshal_unmarshal_inner(t, new224())
        })
        t.run("SHA3-256", function(t: &testing::T) {
            test_marshal_unmarshal_inner(t, new256())
        })
        t.run("SHA3-384", function(t: &testing::T) {
            test_marshal_unmarshal_inner(t, new384())
        })
        t.run("SHA3-512", function(t: &testing::T) {
            test_marshal_unmarshal_inner(t, new512())
        })
        t.run("SHAKE128", function(t: &testing::T) {
            test_marshal_unmarshal_shake(t, new_shake128())
        })
        t.run("SHAKE256", function(t: &testing::T) {
            test_marshal_unmarshal_shake(t, new_shake256())
        })
        t.run("cSHAKE128", function(t: &testing::T) {
            test_marshal_unmarshal_shake(t, new_cshake128("N" as [byte], "S" as [byte]))
        })
        t.run("cSHAKE256", function(t: &testing::T) {
            test_marshal_unmarshal_shake(t, new_cshake256("N" as [byte], "S" as [byte]))
        })
    })
}

// TODO(filippo): move this to crypto/internal/cryptotest.
function test_marshal_unmarshal_inner(mutable t: &testing::T, mutable h: &SHA3) {
    let buf = ([byte])::with_length(200)
    rand::read(buf)
    let n = rand::intn(200)
    h.write(buf)
    let want = h.sum(nil)
    h.reset()
    h.write(buf[..<n])
    let (b, err) = h.marshal_binary()
    if err != nil {
        t.errorf("MarshalBinary: %v", err)
    }
    h.write(bytes::repeat([0], 200))
    {
        let err = h.unmarshal_binary(b)
        if err != nil {
            t.errorf("UnmarshalBinary: %v", err)
        }
    }
    h.write(buf[n..])
    let got = h.sum(nil)
    if not bytes::equal(got, want) {
        t.errorf("got %x, want %x", got, want)
    }
}

// TODO(filippo): move this to crypto/internal/cryptotest.
function test_marshal_unmarshal_shake(mutable t: &testing::T, mutable h: &SHAKE) {
    let buf = ([byte])::with_length(200)
    rand::read(buf)
    let n = rand::intn(200)
    h.write(buf)
    let want = ([byte])::with_length(32)
    h.read(want)
    h.reset()
    h.write(buf[..<n])
    let (b, err) = h.marshal_binary()
    if err != nil {
        t.errorf("MarshalBinary: %v", err)
    }
    h.write(bytes::repeat([0], 200))
    {
        let err = h.unmarshal_binary(b)
        if err != nil {
            t.errorf("UnmarshalBinary: %v", err)
        }
    }
    h.write(buf[n..])
    let got = ([byte])::with_length(32)
    h.read(got)
    if not bytes::equal(got, want) {
        t.errorf("got %x, want %x", got, want)
    }
}

// benchmark_hash tests the speed to hash num buffers of buflen each.
function benchmark_hash(mutable b: &testing::B, h: hash::Hash, size: integer, num: integer) {
    b.stop_timer()
    h.reset()
    let data = sequential_bytes(size)
    b.set_bytes((size * num) as int64)
    b.start_timer()
    let mutable state: [byte] = nil
    {
        let mutable i = 0
        while i < b.n {
            {
                let mutable j = 0
                while j < num {
                    h.write(data)
                    j += 1
                }
            }
            state = h.sum(state[..<0])
            i += 1
        }
    }
    b.stop_timer()
    h.reset()
}

// benchmark_shake is specialized to the Shake instances, which don't
// require a copy on reading output.
function benchmark_shake(mutable b: &testing::B, mutable h: &SHAKE, size: integer, num: integer) {
    b.stop_timer()
    h.reset()
    let data = sequential_bytes(size)
    let d = ([byte])::with_length(32)
    b.set_bytes((size * num) as int64)
    b.start_timer()
    {
        let mutable i = 0
        while i < b.n {
            h.reset()
            {
                let mutable j = 0
                while j < num {
                    h.write(data)
                    j += 1
                }
            }
            h.read(d)
            i += 1
        }
    }
}

export function benchmark_sha3_512_mtu(b: &testing::B) {
    benchmark_hash(b, new512(), 1350, 1)
}

export function benchmark_sha3_384_mtu(b: &testing::B) {
    benchmark_hash(b, new384(), 1350, 1)
}

export function benchmark_sha3_256_mtu(b: &testing::B) {
    benchmark_hash(b, new256(), 1350, 1)
}

export function benchmark_sha3_224_mtu(b: &testing::B) {
    benchmark_hash(b, new224(), 1350, 1)
}

export function benchmark_shake128_mtu(b: &testing::B) {
    benchmark_shake(b, new_shake128(), 1350, 1)
}

export function benchmark_shake256_mtu(b: &testing::B) {
    benchmark_shake(b, new_shake256(), 1350, 1)
}

export function benchmark_shake256_16x(b: &testing::B) {
    benchmark_shake(b, new_shake256(), 16, 1024)
}

export function benchmark_shake256_1_mi_b(b: &testing::B) {
    benchmark_shake(b, new_shake256(), 1024, 1024)
}

export function benchmark_sha3_512_1_mi_b(b: &testing::B) {
    benchmark_hash(b, new512(), 1024, 1024)
}
