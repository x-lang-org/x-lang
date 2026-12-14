// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/mlkem/field_test.go
module mlkem

import bytes
import crypto.rand
import math.big
import math.rand.v2 as mathrand
import strconv
import testing

export function test_field_reduce(mutable t: &testing::T) {
    {
        let mutable a = 0 as uint32
        while a < 2 * Q * Q {
            let got = field_reduce(a)
            let exp = (a % Q) as FieldElement
            if got != exp {
                t.common.fatalf("reduce(%d) = %d, expected %d", a, got, exp)
            }
            a += 1
        }
    }
}

export function test_field_add(mutable t: &testing::T) {
    {
        let mutable a = 0 as FieldElement
        while a < Q {
            {
                let mutable b = 0 as FieldElement
                while b < Q {
                    let got = field_add(a, b)
                    let exp = (a + b) % Q
                    if got != exp {
                        t.common.fatalf("%d + %d = %d, expected %d", a, b, got, exp)
                    }
                    b += 1
                }
            }
            a += 1
        }
    }
}

export function test_field_sub(mutable t: &testing::T) {
    {
        let mutable a = 0 as FieldElement
        while a < Q {
            {
                let mutable b = 0 as FieldElement
                while b < Q {
                    let got = field_sub(a, b)
                    let exp = (a - b + Q) % Q
                    if got != exp {
                        t.common.fatalf("%d - %d = %d, expected %d", a, b, got, exp)
                    }
                    b += 1
                }
            }
            a += 1
        }
    }
}

export function test_field_mul(mutable t: &testing::T) {
    {
        let mutable a = 0 as FieldElement
        while a < Q {
            {
                let mutable b = 0 as FieldElement
                while b < Q {
                    let got = field_mul(a, b)
                    let exp = ((a as uint32) * (b as uint32) % Q) as FieldElement
                    if got != exp {
                        t.common.fatalf("%d * %d = %d, expected %d", a, b, got, exp)
                    }
                    b += 1
                }
            }
            a += 1
        }
    }
}

export function test_decompress_compress(mutable t: &testing::T) {
    for bits in [1, 4, 10] {
        {
            let mutable a = 0 as uint16
            while a < 1 << bits {
                let f = decompress(a, bits)
                if f >= Q {
                    t.common.fatalf("decompress(%d, %d) = %d >= q", a, bits, f)
                }
                let got = compress(f, bits)
                if got != a {
                    t.common.fatalf("compress(decompress(%d, %d), %d) = %d", a, bits, bits, got)
                }
                a += 1
            }
        }
        {
            let mutable a = 0 as FieldElement
            while a < Q {
                let c = compress(a, bits)
                if c >= 1 << bits {
                    t.common.fatalf("compress(%d, %d) = %d >= 2^bits", a, bits, c)
                }
                let got = decompress(c, bits)
                let diff = min(a - got, got - a, a - got + Q, got - a + Q)
                let ceil = Q / (1 << bits)
                if diff > ceil as FieldElement {
                    t.common.fatalf("decompress(compress(%d, %d), %d) = %d (diff %d, max diff %d)", a, bits, bits, got, diff, ceil)
                }
                a += 1
            }
        }
    }
}

export function compress_rat(x: FieldElement, d: uint8) -> uint16 {
    if x >= Q {
        panic("x out of range")
    }
    if d <= 0 or d >= 12 {
        panic("d out of range")
    }
    let mutable precise = big::new_rat((1 << d) * (x as int64), Q)
    let (rounded, err) = strconv::parse_int(precise.float_string(0), 10, 64)
    if err != nil {
        panic(err)
    }
    return (rounded % (1 << d)) as uint16
}

export function test_compress(mutable t: &testing::T) {
    {
        let mutable d = 1
        while d < 12 {
            {
                let mutable n = 0
                while n < Q {
                    let expected = compress_rat(n as FieldElement, d as uint8)
                    let result = compress(n as FieldElement, d as uint8)
                    if result != expected {
                        t.common.errorf("compress(%d, %d): got %d, expected %d", n, d, result, expected)
                    }
                    n += 1
                }
            }
            d += 1
        }
    }
}

export function decompress_rat(y: uint16, d: uint8) -> FieldElement {
    if y >= 1 << d {
        panic("y out of range")
    }
    if d <= 0 or d >= 12 {
        panic("d out of range")
    }
    let mutable precise = big::new_rat(Q * (y as int64), 1 << d)
    let (rounded, err) = strconv::parse_int(precise.float_string(0), 10, 64)
    if err != nil {
        panic(err)
    }
    return (rounded % Q) as FieldElement
}

export function test_decompress(mutable t: &testing::T) {
    {
        let mutable d = 1
        while d < 12 {
            {
                let mutable n = 0
                while n < 1 << d {
                    let expected = decompress_rat(n as uint16, d as uint8)
                    let result = decompress(n as uint16, d as uint8)
                    if result != expected {
                        t.common.errorf("decompress(%d, %d): got %d, expected %d", n, d, result, expected)
                    }
                    n += 1
                }
            }
            d += 1
        }
    }
}

function random_ring_element() -> RingElement {
    let mutable r: RingElement = RingElement::zero()
    for i in 0..<r.length() {
        r[i] = mathrand::int_n(Q) as FieldElement
    }
    return r
}

export function test_encode_decode(mutable t: &testing::T) {
    let f = random_ring_element()
    let b = ([byte])::with_length(12 * N / 8)
    rand::read(b)
    let mutable e1 = ring_compress_and_encode(nil, f, 10)
    let mutable e2 = ring_compress_and_encode10(nil, f)
    if not bytes::equal(e1, e2) {
        t.common.errorf("ringCompressAndEncode = %x, ringCompressAndEncode10 = %x", e1, e2)
    }
    e1 = ring_compress_and_encode(nil, f, 4)
    e2 = ring_compress_and_encode4(nil, f)
    if not bytes::equal(e1, e2) {
        t.common.errorf("ringCompressAndEncode = %x, ringCompressAndEncode4 = %x", e1, e2)
    }
    e1 = ring_compress_and_encode(nil, f, 1)
    e2 = ring_compress_and_encode1(nil, f)
    if not bytes::equal(e1, e2) {
        t.common.errorf("ringCompressAndEncode = %x, ringCompressAndEncode1 = %x", e1, e2)
    }
    let mutable g1 = ring_decode_and_decompress(b[..<ENCODING_SIZE10], 10)
    let mutable g2 = ring_decode_and_decompress10(b as &[byte; 320])
    if g1 != g2 {
        t.common.errorf("ringDecodeAndDecompress = %v, ringDecodeAndDecompress10 = %v", g1, g2)
    }
    g1 = ring_decode_and_decompress(b[..<ENCODING_SIZE4], 4)
    g2 = ring_decode_and_decompress4(b as &[byte; 128])
    if g1 != g2 {
        t.common.errorf("ringDecodeAndDecompress = %v, ringDecodeAndDecompress4 = %v", g1, g2)
    }
    g1 = ring_decode_and_decompress(b[..<ENCODING_SIZE1], 1)
    g2 = ring_decode_and_decompress1(b as &[byte; 32])
    if g1 != g2 {
        t.common.errorf("ringDecodeAndDecompress = %v, ringDecodeAndDecompress1 = %v", g1, g2)
    }
    {
        let mutable d = 1
        while d < 12 {
            let encoding_size = d * N / 8
            let g = ring_decode_and_decompress(b[..<encoding_size], d as uint8)
            let out = ring_compress_and_encode(nil, g, d as uint8)
            if not bytes::equal(out, b[..<encoding_size]) {
                t.common.errorf("roundtrip failed for d = %d", d)
            }
            d += 1
        }
    }
    let mutable g = ring_decode_and_decompress10(b as &[byte; 320])
    let mutable out = ring_compress_and_encode10(nil, g)
    if not bytes::equal(out, b[..<ENCODING_SIZE10]) {
        t.common.errorf("roundtrip failed for specialized 10")
    }
    g = ring_decode_and_decompress4(b as &[byte; 128])
    out = ring_compress_and_encode4(nil, g)
    if not bytes::equal(out, b[..<ENCODING_SIZE4]) {
        t.common.errorf("roundtrip failed for specialized 4")
    }
    g = ring_decode_and_decompress1(b as &[byte; 32])
    out = ring_compress_and_encode1(nil, g)
    if not bytes::equal(out, b[..<ENCODING_SIZE1]) {
        t.common.errorf("roundtrip failed for specialized 1")
    }
}

export function bit_rev7(n: uint8) -> uint8 {
    if n >> 7 != 0 {
        panic("not 7 bits")
    }
    let mutable r: uint8 = 0
    r |= (n >> 6) & 0b0000_0001
    r |= (n >> 4) & 0b0000_0010
    r |= (n >> 2) & 0b0000_0100
    r |= n & 0b0000_1000
    r |= (n << 2) & 0b0001_0000
    r |= (n << 4) & 0b0010_0000
    r |= (n << 6) & 0b0100_0000
    return r
}

export function test_zetas(mutable t: &testing::T) {
    let ζ = big::new_int(17)
    let q = big::new_int(Q)
    for (k, zeta) in zetas {
        let exp = (&big::Int {}).exp(ζ, big::new_int(bit_rev7(k as uint8) as int64), q)
        if big::new_int(zeta as int64).cmp(exp) != 0 {
            t.common.errorf("zetas[%d] = %v, expected %v", k, zeta, exp)
        }
    }
}

export function test_gammas(mutable t: &testing::T) {
    let ζ = big::new_int(17)
    let q = big::new_int(Q)
    for (k, gamma) in gammas {
        let exp = (&big::Int {}).exp(ζ, big::new_int((bit_rev7(k as uint8) as int64) * 2 + 1), q)
        if big::new_int(gamma as int64).cmp(exp) != 0 {
            t.common.errorf("gammas[%d] = %v, expected %v", k, gamma, exp)
        }
    }
}
