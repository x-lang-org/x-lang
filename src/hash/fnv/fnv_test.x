// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/hash/fnv/fnv_test.go
module fnv

import bytes
import encoding
import encoding.binary
import hash
import internal.testhash
import io
import testing

export function test_hash_interface(mutable t: &testing::T) {
    struct Test {
        name: string,
        fn: () -> hash::Hash,
    }
    let fn32 = function(fn: () -> hash::Hash32) -> () -> hash::Hash {
        return function() -> hash::Hash {
            return fn()
        }
    }
    let fn64 = function(fn: () -> hash::Hash64) -> () -> hash::Hash {
        return function() -> hash::Hash {
            return fn()
        }
    }
    let tests: [Test] = [
        Test { name: "32", fn: fn32(new32) }, Test { name: "32a", fn: fn32(new32a) },
        Test { name: "64", fn: fn64(new64) }, Test { name: "64a", fn: fn64(new64a) },
        Test { name: "128", fn: new128 }, Test { name: "128a", fn: new128a }
    ]
    for test in tests {
        t.run(test.name, function(t: &testing::T) {
            testhash::test_hash(t, test.fn)
        })
    }
}

struct Golden {
    out: [byte],
    in: string,
    half_state: string,
}

let golden32: [Golden] = [Golden { out: [0x81, 0x1c, 0x9d, 0xc5], in: "", half_state: "fnv\x01\x81\x1c\x9d\xc5" }, Golden { out: [0x05, 0x0c, 0x5d, 0x7e], in: "a", half_state: "fnv\x01\x81\x1c\x9d\xc5" }, Golden { out: [0x70, 0x77, 0x2d, 0x38], in: "ab", half_state: "fnv\x01\x05\f]~" }, Golden { out: [0x43, 0x9c, 0x2f, 0x4b], in: "abc", half_state: "fnv\x01\x05\f]~" }]

let golden32a: [Golden] = [Golden { out: [0x81, 0x1c, 0x9d, 0xc5], in: "", half_state: "fnv\x02\x81\x1c\x9d\xc5" }, Golden { out: [0xe4, 0x0c, 0x29, 0x2c], in: "a", half_state: "fnv\x02\x81\x1c\x9d\xc5" }, Golden { out: [0x4d, 0x25, 0x05, 0xca], in: "ab", half_state: "fnv\x02\xe4\f)," }, Golden { out: [0x1a, 0x47, 0xe9, 0x0b], in: "abc", half_state: "fnv\x02\xe4\f)," }]

let golden64: [Golden] = [Golden { out: [0xcb, 0xf2, 0x9c, 0xe4, 0x84, 0x22, 0x23, 0x25], in: "", half_state: "fnv\x03\xcb\xf2\x9c\xe4\x84\"#%" }, Golden { out: [0xaf, 0x63, 0xbd, 0x4c, 0x86, 0x01, 0xb7, 0xbe], in: "a", half_state: "fnv\x03\xcb\xf2\x9c\xe4\x84\"#%" }, Golden { out: [0x08, 0x32, 0x67, 0x07, 0xb4, 0xeb, 0x37, 0xb8], in: "ab", half_state: "fnv\x03\xafc\xbdL\x86\x01\xb7\xbe" }, Golden { out: [0xd8, 0xdc, 0xca, 0x18, 0x6b, 0xaf, 0xad, 0xcb], in: "abc", half_state: "fnv\x03\xafc\xbdL\x86\x01\xb7\xbe" }]

let golden64a: [Golden] = [Golden { out: [0xcb, 0xf2, 0x9c, 0xe4, 0x84, 0x22, 0x23, 0x25], in: "", half_state: "fnv\x04\xcb\xf2\x9c\xe4\x84\"#%" }, Golden { out: [0xaf, 0x63, 0xdc, 0x4c, 0x86, 0x01, 0xec, 0x8c], in: "a", half_state: "fnv\x04\xcb\xf2\x9c\xe4\x84\"#%" }, Golden { out: [0x08, 0x9c, 0x44, 0x07, 0xb5, 0x45, 0x98, 0x6a], in: "ab", half_state: "fnv\x04\xafc\xdcL\x86\x01\xec\x8c" }, Golden { out: [0xe7, 0x1f, 0xa2, 0x19, 0x05, 0x41, 0x57, 0x4b], in: "abc", half_state: "fnv\x04\xafc\xdcL\x86\x01\xec\x8c" }]

let golden128: [Golden] = [Golden { out: [0x6c, 0x62, 0x27, 0x2e, 0x07, 0xbb, 0x01, 0x42, 0x62, 0xb8, 0x21, 0x75, 0x62, 0x95, 0xc5, 0x8d], in: "", half_state: "fnv\x05lb'.\a\xbb\x01Bb\xb8!ub\x95ō" }, Golden { out: [0xd2, 0x28, 0xcb, 0x69, 0x10, 0x1a, 0x8c, 0xaf, 0x78, 0x91, 0x2b, 0x70, 0x4e, 0x4a, 0x14, 0x1e], in: "a", half_state: "fnv\x05lb'.\a\xbb\x01Bb\xb8!ub\x95ō" }, Golden { out: [0x8, 0x80, 0x94, 0x5a, 0xee, 0xab, 0x1b, 0xe9, 0x5a, 0xa0, 0x73, 0x30, 0x55, 0x26, 0xc0, 0x88], in: "ab", half_state: "fnv\x05\xd2(\xcbi\x10\x1a\x8c\xafx\x91+pNJ\x14\x1e" }, Golden { out: [0xa6, 0x8b, 0xb2, 0xa4, 0x34, 0x8b, 0x58, 0x22, 0x83, 0x6d, 0xbc, 0x78, 0xc6, 0xae, 0xe7, 0x3b], in: "abc", half_state: "fnv\x05\xd2(\xcbi\x10\x1a\x8c\xafx\x91+pNJ\x14\x1e" }]

let golden128a: [Golden] = [Golden { out: [0x6c, 0x62, 0x27, 0x2e, 0x07, 0xbb, 0x01, 0x42, 0x62, 0xb8, 0x21, 0x75, 0x62, 0x95, 0xc5, 0x8d], in: "", half_state: "fnv\x06lb'.\a\xbb\x01Bb\xb8!ub\x95ō" }, Golden { out: [0xd2, 0x28, 0xcb, 0x69, 0x6f, 0x1a, 0x8c, 0xaf, 0x78, 0x91, 0x2b, 0x70, 0x4e, 0x4a, 0x89, 0x64], in: "a", half_state: "fnv\x06lb'.\a\xbb\x01Bb\xb8!ub\x95ō" }, Golden { out: [0x08, 0x80, 0x95, 0x44, 0xbb, 0xab, 0x1b, 0xe9, 0x5a, 0xa0, 0x73, 0x30, 0x55, 0xb6, 0x9a, 0x62], in: "ab", half_state: "fnv\x06\xd2(\xcbio\x1a\x8c\xafx\x91+pNJ\x89d" }, Golden { out: [0xa6, 0x8d, 0x62, 0x2c, 0xec, 0x8b, 0x58, 0x22, 0x83, 0x6d, 0xbc, 0x79, 0x77, 0xaf, 0x7f, 0x3b], in: "abc", half_state: "fnv\x06\xd2(\xcbio\x1a\x8c\xafx\x91+pNJ\x89d" }]

export function test_golden32(t: &testing::T) {
    test_golden(t, new32(), golden32)
}

export function test_golden32a(t: &testing::T) {
    test_golden(t, new32a(), golden32a)
}

export function test_golden64(t: &testing::T) {
    test_golden(t, new64(), golden64)
}

export function test_golden64a(t: &testing::T) {
    test_golden(t, new64a(), golden64a)
}

export function test_golden128(t: &testing::T) {
    test_golden(t, new128(), golden128)
}

export function test_golden128a(t: &testing::T) {
    test_golden(t, new128a(), golden128a)
}

function test_golden(mutable t: &testing::T, hash: hash::Hash, gold: [Golden]) {
    for g in gold {
        hash.reset()
        let (done, error) = hash.write(g.in as [byte])
        if error != nil {
            t.common.fatalf("write error: %s", error)
        }
        if done != g.in.length() {
            t.common.fatalf("wrote only %d out of %d bytes", done, g.in.length())
        }
        {
            let actual = hash.sum(nil)
            if not bytes::equal(g.out, actual) {
                t.common.errorf("hash(%q) = 0x%x want 0x%x", g.in, actual, g.out)
            }
        }
    }
}

export function test_golden_marshal(mutable t: &testing::T) {
    let tests: [struct { name: string, new_hash: () -> hash::Hash, gold: [Golden] }] = [struct { name: string, new_hash: () -> hash::Hash, gold: [Golden] } { name: "32", new_hash: function() -> hash::Hash {
        return new32()
    }, gold: golden32 }, struct { name: string, new_hash: () -> hash::Hash, gold: [Golden] } { name: "32a", new_hash: function() -> hash::Hash {
        return new32a()
    }, gold: golden32a }, struct { name: string, new_hash: () -> hash::Hash, gold: [Golden] } { name: "64", new_hash: function() -> hash::Hash {
        return new64()
    }, gold: golden64 }, struct { name: string, new_hash: () -> hash::Hash, gold: [Golden] } { name: "64a", new_hash: function() -> hash::Hash {
        return new64a()
    }, gold: golden64a }, struct { name: string, new_hash: () -> hash::Hash, gold: [Golden] } { name: "128", new_hash: function() -> hash::Hash {
        return new128()
    }, gold: golden128 }, struct { name: string, new_hash: () -> hash::Hash, gold: [Golden] } { name: "128a", new_hash: function() -> hash::Hash {
        return new128a()
    }, gold: golden128a }]
    for tt in tests {
        t.run(tt.name, function(mutable t: &testing::T) {
            for g in tt.gold {
                let h = tt.new_hash()
                let h2 = tt.new_hash()
                io::write_string(h, g.in[..<g.in.length() / 2])
                let (state, mutable err) = (assert_as<encoding::BinaryMarshaler>(h)).marshal_binary()
                if err != nil {
                    t.common.errorf("could not marshal: %v", err)
                    continue
                }
                let mutable state_append: [byte] = nil
                (state_append, err) = (assert_as<encoding::BinaryAppender>(h)).append_binary(([byte])::with_length_and_capacity(4, 32))
                if err != nil {
                    t.common.errorf("could not marshal: %v", err)
                    continue
                }
                state_append = state_append[4..]
                if state as string != g.half_state {
                    t.common.errorf("checksum(%q) state = %q, want %q", g.in, state, g.half_state)
                    continue
                }
                if state_append as string != g.half_state {
                    t.common.errorf("checksum(%q) state = %q, want %q", g.in, state_append, g.half_state)
                    continue
                }
                {
                    let err = (assert_as<encoding::BinaryUnmarshaler>(h2)).unmarshal_binary(state)
                    if err != nil {
                        t.common.errorf("could not unmarshal: %v", err)
                        continue
                    }
                }
                io::write_string(h, g.in[g.in.length() / 2..])
                io::write_string(h2, g.in[g.in.length() / 2..])
                {
                    let actual = h.sum(nil)
                    let actual2 = h2.sum(nil)
                    if not bytes::equal(actual, actual2) {
                        t.common.errorf("hash(%q) = 0x%x != marshaled 0x%x", g.in, actual, actual2)
                    }
                }
            }
        })
    }
}

export function test_integrity32(t: &testing::T) {
    test_integrity(t, new32())
}

export function test_integrity32a(t: &testing::T) {
    test_integrity(t, new32a())
}

export function test_integrity64(t: &testing::T) {
    test_integrity(t, new64())
}

export function test_integrity64a(t: &testing::T) {
    test_integrity(t, new64a())
}

export function test_integrity128(t: &testing::T) {
    test_integrity(t, new128())
}

export function test_integrity128a(t: &testing::T) {
    test_integrity(t, new128a())
}

function test_integrity(mutable t: &testing::T, h: hash::Hash) {
    let data: [byte] = ['1', '2', 3, 4, 5]
    h.write(data)
    let sum = h.sum(nil)
    {
        let size = h.size()
        if size != sum.length() {
            t.common.fatalf("Size()=%d but len(Sum())=%d", size, sum.length())
        }
    }
    {
        let a = h.sum(nil)
        if not bytes::equal(sum, a) {
            t.common.fatalf("first Sum()=0x%x, second Sum()=0x%x", sum, a)
        }
    }
    h.reset()
    h.write(data)
    {
        let a = h.sum(nil)
        if not bytes::equal(sum, a) {
            t.common.fatalf("Sum()=0x%x, but after Reset() Sum()=0x%x", sum, a)
        }
    }
    h.reset()
    h.write(data[..<2])
    h.write(data[2..])
    {
        let a = h.sum(nil)
        if not bytes::equal(sum, a) {
            t.common.fatalf("Sum()=0x%x, but with partial writes, Sum()=0x%x", sum, a)
        }
    }
    when h.size() is {
        4 => {
            let sum32 = (assert_as<hash::Hash32>(h)).sum32()
            if sum32 != binary::big_endian.uint32(sum) {
                t.common.fatalf("Sum()=0x%x, but Sum32()=0x%x", sum, sum32)
            }
        }
        8 => {
            let sum64 = (assert_as<hash::Hash64>(h)).sum64()
            if sum64 != binary::big_endian.uint64(sum) {
                t.common.fatalf("Sum()=0x%x, but Sum64()=0x%x", sum, sum64)
            }
        }
        16 => {
        }
    }
}

export function benchmark_fnv32_kb(b: &testing::B) {
    benchmark_kb(b, new32())
}

export function benchmark_fnv32a_kb(b: &testing::B) {
    benchmark_kb(b, new32a())
}

export function benchmark_fnv64_kb(b: &testing::B) {
    benchmark_kb(b, new64())
}

export function benchmark_fnv64a_kb(b: &testing::B) {
    benchmark_kb(b, new64a())
}

export function benchmark_fnv128_kb(b: &testing::B) {
    benchmark_kb(b, new128())
}

export function benchmark_fnv128a_kb(b: &testing::B) {
    benchmark_kb(b, new128a())
}

function benchmark_kb(mutable b: &testing::B, h: hash::Hash) {
    b.set_bytes(1024)
    let mutable data = ([byte])::with_length(1024)
    for i in 0..<data.length() {
        data[i] = i as byte
    }
    let in = ([byte])::with_capacity(h.size())
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            h.reset()
            h.write(data)
            h.sum(in)
            i += 1
        }
    }
}
