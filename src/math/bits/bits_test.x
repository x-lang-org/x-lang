// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/bits/bits_test.go
module bits_test

import math.bits as .
import runtime
import testing
import unsafe

//go:linkname test_uint_size math/bits.TestUintSize
export function test_uint_size(mutable t: &testing::T) {
    let x: uint = 0
    {
        let want = unsafe::sizeof(x) * 8
        if UINT_SIZE != want {
            t.fatalf("UintSize = %d; want %d", UINT_SIZE, want)
        }
    }
}

//go:linkname test_leading_zeros math/bits.TestLeadingZeros
export function test_leading_zeros(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i < 256 {
            let nlz = tab[i].nlz
            {
                let mutable k = 0
                while k < 64 - 8 {
                    let x = (i as uint64) << (k as uint)
                    if x <= (1 << 8) - 1 {
                        let got = leading_zeros8(x as uint8)
                        let mutable want = nlz - k + 8 - 8
                        if x == 0 {
                            want = 8
                        }
                        if got != want {
                            t.fatalf("LeadingZeros8(%#02x) == %d; want %d", x, got, want)
                        }
                    }
                    if x <= (1 << 16) - 1 {
                        let got = leading_zeros16(x as uint16)
                        let mutable want = nlz - k + 16 - 8
                        if x == 0 {
                            want = 16
                        }
                        if got != want {
                            t.fatalf("LeadingZeros16(%#04x) == %d; want %d", x, got, want)
                        }
                    }
                    if x <= (1 << 32) - 1 {
                        let mutable got = leading_zeros32(x as uint32)
                        let mutable want = nlz - k + 32 - 8
                        if x == 0 {
                            want = 32
                        }
                        if got != want {
                            t.fatalf("LeadingZeros32(%#08x) == %d; want %d", x, got, want)
                        }
                        if UINT_SIZE == 32 {
                            got = leading_zeros(x as uint)
                            if got != want {
                                t.fatalf("LeadingZeros(%#08x) == %d; want %d", x, got, want)
                            }
                        }
                    }
                    if x <= (1 << 64) - 1 {
                        let mutable got = leading_zeros64(x as uint64)
                        let mutable want = nlz - k + 64 - 8
                        if x == 0 {
                            want = 64
                        }
                        if got != want {
                            t.fatalf("LeadingZeros64(%#016x) == %d; want %d", x, got, want)
                        }
                        if UINT_SIZE == 64 {
                            got = leading_zeros(x as uint)
                            if got != want {
                                t.fatalf("LeadingZeros(%#016x) == %d; want %d", x, got, want)
                            }
                        }
                    }
                    k += 1
                }
            }
            i += 1
        }
    }
}

//go:linkname input math/bits.Input
// Exported (global) variable serving as input for some
// of the benchmarks to ensure side-effect free calls
// are not optimized away.
export let input: uint64 = de_bruijn64

//go:linkname output math/bits.Output
// Exported (global) variable to store function results
// during benchmarking to ensure side-effect free calls
// are not optimized away.
export let mutable output: integer

//go:linkname benchmark_leading_zeros math/bits.BenchmarkLeadingZeros
export function benchmark_leading_zeros(b: &testing::B) {
    let mutable s: integer = 0
    {
        let mutable i = 0
        while i < b.n {
            s += leading_zeros((input as uint) >> ((i as uint) % UINT_SIZE))
            i += 1
        }
    }
    output = s
}

//go:linkname benchmark_leading_zeros8 math/bits.BenchmarkLeadingZeros8
export function benchmark_leading_zeros8(b: &testing::B) {
    let mutable s: integer = 0
    {
        let mutable i = 0
        while i < b.n {
            s += leading_zeros8((input as uint8) >> ((i as uint) % 8))
            i += 1
        }
    }
    output = s
}

//go:linkname benchmark_leading_zeros16 math/bits.BenchmarkLeadingZeros16
export function benchmark_leading_zeros16(b: &testing::B) {
    let mutable s: integer = 0
    {
        let mutable i = 0
        while i < b.n {
            s += leading_zeros16((input as uint16) >> ((i as uint) % 16))
            i += 1
        }
    }
    output = s
}

//go:linkname benchmark_leading_zeros32 math/bits.BenchmarkLeadingZeros32
export function benchmark_leading_zeros32(b: &testing::B) {
    let mutable s: integer = 0
    {
        let mutable i = 0
        while i < b.n {
            s += leading_zeros32((input as uint32) >> ((i as uint) % 32))
            i += 1
        }
    }
    output = s
}

//go:linkname benchmark_leading_zeros64 math/bits.BenchmarkLeadingZeros64
export function benchmark_leading_zeros64(b: &testing::B) {
    let mutable s: integer = 0
    {
        let mutable i = 0
        while i < b.n {
            s += leading_zeros64((input as uint64) >> ((i as uint) % 64))
            i += 1
        }
    }
    output = s
}

//go:linkname test_trailing_zeros math/bits.TestTrailingZeros
export function test_trailing_zeros(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i < 256 {
            let ntz = tab[i].ntz
            {
                let mutable k = 0
                while k < 64 - 8 {
                    let x = (i as uint64) << (k as uint)
                    let mutable want = ntz + k
                    if x <= (1 << 8) - 1 {
                        let got = trailing_zeros8(x as uint8)
                        if x == 0 {
                            want = 8
                        }
                        if got != want {
                            t.fatalf("TrailingZeros8(%#02x) == %d; want %d", x, got, want)
                        }
                    }
                    if x <= (1 << 16) - 1 {
                        let got = trailing_zeros16(x as uint16)
                        if x == 0 {
                            want = 16
                        }
                        if got != want {
                            t.fatalf("TrailingZeros16(%#04x) == %d; want %d", x, got, want)
                        }
                    }
                    if x <= (1 << 32) - 1 {
                        let mutable got = trailing_zeros32(x as uint32)
                        if x == 0 {
                            want = 32
                        }
                        if got != want {
                            t.fatalf("TrailingZeros32(%#08x) == %d; want %d", x, got, want)
                        }
                        if UINT_SIZE == 32 {
                            got = trailing_zeros(x as uint)
                            if got != want {
                                t.fatalf("TrailingZeros(%#08x) == %d; want %d", x, got, want)
                            }
                        }
                    }
                    if x <= (1 << 64) - 1 {
                        let mutable got = trailing_zeros64(x as uint64)
                        if x == 0 {
                            want = 64
                        }
                        if got != want {
                            t.fatalf("TrailingZeros64(%#016x) == %d; want %d", x, got, want)
                        }
                        if UINT_SIZE == 64 {
                            got = trailing_zeros(x as uint)
                            if got != want {
                                t.fatalf("TrailingZeros(%#016x) == %d; want %d", x, got, want)
                            }
                        }
                    }
                    k += 1
                }
            }
            i += 1
        }
    }
}

//go:linkname benchmark_trailing_zeros math/bits.BenchmarkTrailingZeros
export function benchmark_trailing_zeros(b: &testing::B) {
    let mutable s: integer = 0
    {
        let mutable i = 0
        while i < b.n {
            s += trailing_zeros((input as uint) << ((i as uint) % UINT_SIZE))
            i += 1
        }
    }
    output = s
}

//go:linkname benchmark_trailing_zeros8 math/bits.BenchmarkTrailingZeros8
export function benchmark_trailing_zeros8(b: &testing::B) {
    let mutable s: integer = 0
    {
        let mutable i = 0
        while i < b.n {
            s += trailing_zeros8((input as uint8) << ((i as uint) % 8))
            i += 1
        }
    }
    output = s
}

//go:linkname benchmark_trailing_zeros16 math/bits.BenchmarkTrailingZeros16
export function benchmark_trailing_zeros16(b: &testing::B) {
    let mutable s: integer = 0
    {
        let mutable i = 0
        while i < b.n {
            s += trailing_zeros16((input as uint16) << ((i as uint) % 16))
            i += 1
        }
    }
    output = s
}

//go:linkname benchmark_trailing_zeros32 math/bits.BenchmarkTrailingZeros32
export function benchmark_trailing_zeros32(b: &testing::B) {
    let mutable s: integer = 0
    {
        let mutable i = 0
        while i < b.n {
            s += trailing_zeros32((input as uint32) << ((i as uint) % 32))
            i += 1
        }
    }
    output = s
}

//go:linkname benchmark_trailing_zeros64 math/bits.BenchmarkTrailingZeros64
export function benchmark_trailing_zeros64(b: &testing::B) {
    let mutable s: integer = 0
    {
        let mutable i = 0
        while i < b.n {
            s += trailing_zeros64((input as uint64) << ((i as uint) % 64))
            i += 1
        }
    }
    output = s
}

//go:linkname test_ones_count math/bits.TestOnesCount
export function test_ones_count(t: &testing::T) {
    let mutable x: uint64 = 0
    {
        let mutable i = 0
        while i <= 64 {
            test_ones_count_inner(t, x, i)
            x = (x << 1) | 1
            i += 1
        }
    }
    {
        let mutable i = 64
        while i >= 0 {
            test_ones_count_inner(t, x, i)
            x = x << 1
            i -= 1
        }
    }
    {
        let mutable i = 0
        while i < 256 {
            {
                let mutable k = 0
                while k < 64 - 8 {
                    test_ones_count_inner(t, (i as uint64) << (k as uint), tab[i].pop)
                    k += 1
                }
            }
            i += 1
        }
    }
}

//go:linkname test_ones_count_inner math/bits.testOnesCount
function test_ones_count_inner(mutable t: &testing::T, x: uint64, want: integer) {
    if x <= (1 << 8) - 1 {
        let got = ones_count8(x as uint8)
        if got != want {
            t.fatalf("OnesCount8(%#02x) == %d; want %d", x as uint8, got, want)
        }
    }
    if x <= (1 << 16) - 1 {
        let got = ones_count16(x as uint16)
        if got != want {
            t.fatalf("OnesCount16(%#04x) == %d; want %d", x as uint16, got, want)
        }
    }
    if x <= (1 << 32) - 1 {
        let mutable got = ones_count32(x as uint32)
        if got != want {
            t.fatalf("OnesCount32(%#08x) == %d; want %d", x as uint32, got, want)
        }
        if UINT_SIZE == 32 {
            got = ones_count(x as uint)
            if got != want {
                t.fatalf("OnesCount(%#08x) == %d; want %d", x as uint32, got, want)
            }
        }
    }
    if x <= (1 << 64) - 1 {
        let mutable got = ones_count64(x as uint64)
        if got != want {
            t.fatalf("OnesCount64(%#016x) == %d; want %d", x, got, want)
        }
        if UINT_SIZE == 64 {
            got = ones_count(x as uint)
            if got != want {
                t.fatalf("OnesCount(%#016x) == %d; want %d", x, got, want)
            }
        }
    }
}

//go:linkname benchmark_ones_count math/bits.BenchmarkOnesCount
export function benchmark_ones_count(b: &testing::B) {
    let mutable s: integer = 0
    {
        let mutable i = 0
        while i < b.n {
            s += ones_count(input as uint)
            i += 1
        }
    }
    output = s
}

//go:linkname benchmark_ones_count8 math/bits.BenchmarkOnesCount8
export function benchmark_ones_count8(b: &testing::B) {
    let mutable s: integer = 0
    {
        let mutable i = 0
        while i < b.n {
            s += ones_count8(input as uint8)
            i += 1
        }
    }
    output = s
}

//go:linkname benchmark_ones_count16 math/bits.BenchmarkOnesCount16
export function benchmark_ones_count16(b: &testing::B) {
    let mutable s: integer = 0
    {
        let mutable i = 0
        while i < b.n {
            s += ones_count16(input as uint16)
            i += 1
        }
    }
    output = s
}

//go:linkname benchmark_ones_count32 math/bits.BenchmarkOnesCount32
export function benchmark_ones_count32(b: &testing::B) {
    let mutable s: integer = 0
    {
        let mutable i = 0
        while i < b.n {
            s += ones_count32(input as uint32)
            i += 1
        }
    }
    output = s
}

//go:linkname benchmark_ones_count64 math/bits.BenchmarkOnesCount64
export function benchmark_ones_count64(b: &testing::B) {
    let mutable s: integer = 0
    {
        let mutable i = 0
        while i < b.n {
            s += ones_count64(input as uint64)
            i += 1
        }
    }
    output = s
}

//go:linkname test_rotate_left math/bits.TestRotateLeft
export function test_rotate_left(mutable t: &testing::T) {
    let m: uint64 = de_bruijn64
    {
        let mutable k = 0 as uint
        while k < 128 {
            let x8 = m as uint8
            let mutable got8 = rotate_left8(x8, k as integer)
            let want8 = (x8 << (k & 0x7)) | (x8 >> (8 - (k & 0x7)))
            if got8 != want8 {
                t.fatalf("RotateLeft8(%#02x, %d) == %#02x; want %#02x", x8, k, got8, want8)
            }
            got8 = rotate_left8(want8, -(k as integer))
            if got8 != x8 {
                t.fatalf("RotateLeft8(%#02x, -%d) == %#02x; want %#02x", want8, k, got8, x8)
            }
            let x16 = m as uint16
            let mutable got16 = rotate_left16(x16, k as integer)
            let want16 = (x16 << (k & 0xf)) | (x16 >> (16 - (k & 0xf)))
            if got16 != want16 {
                t.fatalf("RotateLeft16(%#04x, %d) == %#04x; want %#04x", x16, k, got16, want16)
            }
            got16 = rotate_left16(want16, -(k as integer))
            if got16 != x16 {
                t.fatalf("RotateLeft16(%#04x, -%d) == %#04x; want %#04x", want16, k, got16, x16)
            }
            let x32 = m as uint32
            let mutable got32 = rotate_left32(x32, k as integer)
            let want32 = (x32 << (k & 0x1f)) | (x32 >> (32 - (k & 0x1f)))
            if got32 != want32 {
                t.fatalf("RotateLeft32(%#08x, %d) == %#08x; want %#08x", x32, k, got32, want32)
            }
            got32 = rotate_left32(want32, -(k as integer))
            if got32 != x32 {
                t.fatalf("RotateLeft32(%#08x, -%d) == %#08x; want %#08x", want32, k, got32, x32)
            }
            if UINT_SIZE == 32 {
                let x = m as uint
                let mutable got = rotate_left(x, k as integer)
                let want = (x << (k & 0x1f)) | (x >> (32 - (k & 0x1f)))
                if got != want {
                    t.fatalf("RotateLeft(%#08x, %d) == %#08x; want %#08x", x, k, got, want)
                }
                got = rotate_left(want, -(k as integer))
                if got != x {
                    t.fatalf("RotateLeft(%#08x, -%d) == %#08x; want %#08x", want, k, got, x)
                }
            }
            let x64 = m as uint64
            let mutable got64 = rotate_left64(x64, k as integer)
            let want64 = (x64 << (k & 0x3f)) | (x64 >> (64 - (k & 0x3f)))
            if got64 != want64 {
                t.fatalf("RotateLeft64(%#016x, %d) == %#016x; want %#016x", x64, k, got64, want64)
            }
            got64 = rotate_left64(want64, -(k as integer))
            if got64 != x64 {
                t.fatalf("RotateLeft64(%#016x, -%d) == %#016x; want %#016x", want64, k, got64, x64)
            }
            if UINT_SIZE == 64 {
                let x = m as uint
                let mutable got = rotate_left(x, k as integer)
                let want = (x << (k & 0x3f)) | (x >> (64 - (k & 0x3f)))
                if got != want {
                    t.fatalf("RotateLeft(%#016x, %d) == %#016x; want %#016x", x, k, got, want)
                }
                got = rotate_left(want, -(k as integer))
                if got != x {
                    t.fatalf("RotateLeft(%#08x, -%d) == %#08x; want %#08x", want, k, got, x)
                }
            }
            k += 1
        }
    }
}

//go:linkname benchmark_rotate_left math/bits.BenchmarkRotateLeft
export function benchmark_rotate_left(b: &testing::B) {
    let mutable s: uint = 0
    {
        let mutable i = 0
        while i < b.n {
            s += rotate_left(input as uint, i)
            i += 1
        }
    }
    output = s as integer
}

//go:linkname benchmark_rotate_left8 math/bits.BenchmarkRotateLeft8
export function benchmark_rotate_left8(b: &testing::B) {
    let mutable s: uint8 = 0
    {
        let mutable i = 0
        while i < b.n {
            s += rotate_left8(input as uint8, i)
            i += 1
        }
    }
    output = s as integer
}

//go:linkname benchmark_rotate_left16 math/bits.BenchmarkRotateLeft16
export function benchmark_rotate_left16(b: &testing::B) {
    let mutable s: uint16 = 0
    {
        let mutable i = 0
        while i < b.n {
            s += rotate_left16(input as uint16, i)
            i += 1
        }
    }
    output = s as integer
}

//go:linkname benchmark_rotate_left32 math/bits.BenchmarkRotateLeft32
export function benchmark_rotate_left32(b: &testing::B) {
    let mutable s: uint32 = 0
    {
        let mutable i = 0
        while i < b.n {
            s += rotate_left32(input as uint32, i)
            i += 1
        }
    }
    output = s as integer
}

//go:linkname benchmark_rotate_left64 math/bits.BenchmarkRotateLeft64
export function benchmark_rotate_left64(b: &testing::B) {
    let mutable s: uint64 = 0
    {
        let mutable i = 0
        while i < b.n {
            s += rotate_left64(input as uint64, i)
            i += 1
        }
    }
    output = s as integer
}

//go:linkname test_reverse math/bits.TestReverse
export function test_reverse(t: &testing::T) {
    {
        let mutable i = 0 as uint
        while i < 64 {
            test_reverse_inner(t, (1 as uint64) << i, (1 as uint64) << (63 - i))
            i += 1
        }
    }
    for test in [
        struct { x: uint64, r: uint64 } { x: 0, r: 0 },
        struct { x: uint64, r: uint64 } { x: 0x1, r: 0x8 << 60 },
        struct { x: uint64, r: uint64 } { x: 0x2, r: 0x4 << 60 },
        struct { x: uint64, r: uint64 } { x: 0x3, r: 0xc << 60 },
        struct { x: uint64, r: uint64 } { x: 0x4, r: 0x2 << 60 },
        struct { x: uint64, r: uint64 } { x: 0x5, r: 0xa << 60 },
        struct { x: uint64, r: uint64 } { x: 0x6, r: 0x6 << 60 },
        struct { x: uint64, r: uint64 } { x: 0x7, r: 0xe << 60 },
        struct { x: uint64, r: uint64 } { x: 0x8, r: 0x1 << 60 },
        struct { x: uint64, r: uint64 } { x: 0x9, r: 0x9 << 60 },
        struct { x: uint64, r: uint64 } { x: 0xa, r: 0x5 << 60 },
        struct { x: uint64, r: uint64 } { x: 0xb, r: 0xd << 60 },
        struct { x: uint64, r: uint64 } { x: 0xc, r: 0x3 << 60 },
        struct { x: uint64, r: uint64 } { x: 0xd, r: 0xb << 60 },
        struct { x: uint64, r: uint64 } { x: 0xe, r: 0x7 << 60 },
        struct { x: uint64, r: uint64 } { x: 0xf, r: 0xf << 60 },
        struct { x: uint64, r: uint64 } { x: 0x5686487, r: 0xe12616a000000000 },
        struct { x: uint64, r: uint64 } { x: 0x0123456789abcdef, r: 0xf7b3d591e6a2c480 }
    ] {
        test_reverse_inner(t, test.x, test.r)
        test_reverse_inner(t, test.r, test.x)
    }
}

//go:linkname test_reverse_inner math/bits.testReverse
function test_reverse_inner(mutable t: &testing::T, x64: uint64, want64: uint64) {
    let x8 = x64 as uint8
    let got8 = reverse8(x8)
    let want8 = (want64 >> (64 - 8)) as uint8
    if got8 != want8 {
        t.fatalf("Reverse8(%#02x) == %#02x; want %#02x", x8, got8, want8)
    }
    let x16 = x64 as uint16
    let got16 = reverse16(x16)
    let want16 = (want64 >> (64 - 16)) as uint16
    if got16 != want16 {
        t.fatalf("Reverse16(%#04x) == %#04x; want %#04x", x16, got16, want16)
    }
    let x32 = x64 as uint32
    let got32 = reverse32(x32)
    let want32 = (want64 >> (64 - 32)) as uint32
    if got32 != want32 {
        t.fatalf("Reverse32(%#08x) == %#08x; want %#08x", x32, got32, want32)
    }
    if UINT_SIZE == 32 {
        let x = x32 as uint
        let got = reverse(x)
        let want = want32 as uint
        if got != want {
            t.fatalf("Reverse(%#08x) == %#08x; want %#08x", x, got, want)
        }
    }
    let got64 = reverse64(x64)
    if got64 != want64 {
        t.fatalf("Reverse64(%#016x) == %#016x; want %#016x", x64, got64, want64)
    }
    if UINT_SIZE == 64 {
        let x = x64 as uint
        let got = reverse(x)
        let want = want64 as uint
        if got != want {
            t.fatalf("Reverse(%#08x) == %#016x; want %#016x", x, got, want)
        }
    }
}

//go:linkname benchmark_reverse math/bits.BenchmarkReverse
export function benchmark_reverse(b: &testing::B) {
    let mutable s: uint = 0
    {
        let mutable i = 0
        while i < b.n {
            s += reverse(i as uint)
            i += 1
        }
    }
    output = s as integer
}

//go:linkname benchmark_reverse8 math/bits.BenchmarkReverse8
export function benchmark_reverse8(b: &testing::B) {
    let mutable s: uint8 = 0
    {
        let mutable i = 0
        while i < b.n {
            s += reverse8(i as uint8)
            i += 1
        }
    }
    output = s as integer
}

//go:linkname benchmark_reverse16 math/bits.BenchmarkReverse16
export function benchmark_reverse16(b: &testing::B) {
    let mutable s: uint16 = 0
    {
        let mutable i = 0
        while i < b.n {
            s += reverse16(i as uint16)
            i += 1
        }
    }
    output = s as integer
}

//go:linkname benchmark_reverse32 math/bits.BenchmarkReverse32
export function benchmark_reverse32(b: &testing::B) {
    let mutable s: uint32 = 0
    {
        let mutable i = 0
        while i < b.n {
            s += reverse32(i as uint32)
            i += 1
        }
    }
    output = s as integer
}

//go:linkname benchmark_reverse64 math/bits.BenchmarkReverse64
export function benchmark_reverse64(b: &testing::B) {
    let mutable s: uint64 = 0
    {
        let mutable i = 0
        while i < b.n {
            s += reverse64(i as uint64)
            i += 1
        }
    }
    output = s as integer
}

//go:linkname test_reverse_bytes math/bits.TestReverseBytes
export function test_reverse_bytes(t: &testing::T) {
    for test in [
        struct { x: uint64, r: uint64 } { x: 0, r: 0 },
        struct { x: uint64, r: uint64 } { x: 0x01, r: 0x01 << 56 },
        struct { x: uint64, r: uint64 } { x: 0x0123, r: 0x2301 << 48 },
        struct { x: uint64, r: uint64 } { x: 0x012345, r: 0x452301 << 40 },
        struct { x: uint64, r: uint64 } { x: 0x01234567, r: 0x67452301 << 32 },
        struct { x: uint64, r: uint64 } { x: 0x0123456789, r: 0x8967452301 << 24 },
        struct { x: uint64, r: uint64 } { x: 0x0123456789ab, r: 0xab8967452301 << 16 },
        struct { x: uint64, r: uint64 } { x: 0x0123456789abcd, r: 0xcdab8967452301 << 8 },
        struct { x: uint64, r: uint64 } { x: 0x0123456789abcdef, r: 0xefcdab8967452301 << 0 }
    ] {
        test_reverse_bytes_inner(t, test.x, test.r)
        test_reverse_bytes_inner(t, test.r, test.x)
    }
}

//go:linkname test_reverse_bytes_inner math/bits.testReverseBytes
function test_reverse_bytes_inner(mutable t: &testing::T, x64: uint64, want64: uint64) {
    let x16 = x64 as uint16
    let got16 = reverse_bytes16(x16)
    let want16 = (want64 >> (64 - 16)) as uint16
    if got16 != want16 {
        t.fatalf("ReverseBytes16(%#04x) == %#04x; want %#04x", x16, got16, want16)
    }
    let x32 = x64 as uint32
    let got32 = reverse_bytes32(x32)
    let want32 = (want64 >> (64 - 32)) as uint32
    if got32 != want32 {
        t.fatalf("ReverseBytes32(%#08x) == %#08x; want %#08x", x32, got32, want32)
    }
    if UINT_SIZE == 32 {
        let x = x32 as uint
        let got = reverse_bytes(x)
        let want = want32 as uint
        if got != want {
            t.fatalf("ReverseBytes(%#08x) == %#08x; want %#08x", x, got, want)
        }
    }
    let got64 = reverse_bytes64(x64)
    if got64 != want64 {
        t.fatalf("ReverseBytes64(%#016x) == %#016x; want %#016x", x64, got64, want64)
    }
    if UINT_SIZE == 64 {
        let x = x64 as uint
        let got = reverse_bytes(x)
        let want = want64 as uint
        if got != want {
            t.fatalf("ReverseBytes(%#016x) == %#016x; want %#016x", x, got, want)
        }
    }
}

//go:linkname benchmark_reverse_bytes math/bits.BenchmarkReverseBytes
export function benchmark_reverse_bytes(b: &testing::B) {
    let mutable s: uint = 0
    {
        let mutable i = 0
        while i < b.n {
            s += reverse_bytes(i as uint)
            i += 1
        }
    }
    output = s as integer
}

//go:linkname benchmark_reverse_bytes16 math/bits.BenchmarkReverseBytes16
export function benchmark_reverse_bytes16(b: &testing::B) {
    let mutable s: uint16 = 0
    {
        let mutable i = 0
        while i < b.n {
            s += reverse_bytes16(i as uint16)
            i += 1
        }
    }
    output = s as integer
}

//go:linkname benchmark_reverse_bytes32 math/bits.BenchmarkReverseBytes32
export function benchmark_reverse_bytes32(b: &testing::B) {
    let mutable s: uint32 = 0
    {
        let mutable i = 0
        while i < b.n {
            s += reverse_bytes32(i as uint32)
            i += 1
        }
    }
    output = s as integer
}

//go:linkname benchmark_reverse_bytes64 math/bits.BenchmarkReverseBytes64
export function benchmark_reverse_bytes64(b: &testing::B) {
    let mutable s: uint64 = 0
    {
        let mutable i = 0
        while i < b.n {
            s += reverse_bytes64(i as uint64)
            i += 1
        }
    }
    output = s as integer
}

//go:linkname test_len math/bits.TestLen
export function test_len(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i < 256 {
            let len = 8 - tab[i].nlz
            {
                let mutable k = 0
                while k < 64 - 8 {
                    let x = (i as uint64) << (k as uint)
                    let mutable want = 0
                    if x != 0 {
                        want = len + k
                    }
                    if x <= (1 << 8) - 1 {
                        let got = len8(x as uint8)
                        if got != want {
                            t.fatalf("Len8(%#02x) == %d; want %d", x, got, want)
                        }
                    }
                    if x <= (1 << 16) - 1 {
                        let got = len16(x as uint16)
                        if got != want {
                            t.fatalf("Len16(%#04x) == %d; want %d", x, got, want)
                        }
                    }
                    if x <= (1 << 32) - 1 {
                        let got = len32(x as uint32)
                        if got != want {
                            t.fatalf("Len32(%#08x) == %d; want %d", x, got, want)
                        }
                        if UINT_SIZE == 32 {
                            let got = len(x as uint)
                            if got != want {
                                t.fatalf("Len(%#08x) == %d; want %d", x, got, want)
                            }
                        }
                    }
                    if x <= (1 << 64) - 1 {
                        let got = len64(x as uint64)
                        if got != want {
                            t.fatalf("Len64(%#016x) == %d; want %d", x, got, want)
                        }
                        if UINT_SIZE == 64 {
                            let got = len(x as uint)
                            if got != want {
                                t.fatalf("Len(%#016x) == %d; want %d", x, got, want)
                            }
                        }
                    }
                    k += 1
                }
            }
            i += 1
        }
    }
}

const M = (1 << UINT_SIZE) - 1

const M32 = (1 << 32) - 1

const M64 = (1 << 64) - 1

//go:linkname test_add_sub_uint math/bits.TestAddSubUint
export function test_add_sub_uint(mutable t: &testing::T) {
    let test = function(msg: string, f: (uint, uint, uint) -> (uint, uint), x: uint, y: uint, c: uint, z: uint, cout: uint) {
        let (z1, cout1) = f(x, y, c)
        if z1 != z or cout1 != cout {
            t.errorf("%s: got z:cout = %#x:%#x; want %#x:%#x", msg, z1, cout1, z, cout)
        }
    }
    for a in [
        struct { x: uint, y: uint, c: uint, z: uint, cout: uint } { x: 0, y: 0, c: 0, z: 0, cout: 0 },
        struct { x: uint, y: uint, c: uint, z: uint, cout: uint } { x: 0, y: 1, c: 0, z: 1, cout: 0 },
        struct { x: uint, y: uint, c: uint, z: uint, cout: uint } { x: 0, y: 0, c: 1, z: 1, cout: 0 },
        struct { x: uint, y: uint, c: uint, z: uint, cout: uint } { x: 0, y: 1, c: 1, z: 2, cout: 0 },
        struct { x: uint, y: uint, c: uint, z: uint, cout: uint } { x: 12345, y: 67890, c: 0, z: 80235, cout: 0 },
        struct { x: uint, y: uint, c: uint, z: uint, cout: uint } { x: 12345, y: 67890, c: 1, z: 80236, cout: 0 },
        struct { x: uint, y: uint, c: uint, z: uint, cout: uint } { x: M, y: 1, c: 0, z: 0, cout: 1 },
        struct { x: uint, y: uint, c: uint, z: uint, cout: uint } { x: M, y: 0, c: 1, z: 0, cout: 1 },
        struct { x: uint, y: uint, c: uint, z: uint, cout: uint } { x: M, y: 1, c: 1, z: 1, cout: 1 },
        struct { x: uint, y: uint, c: uint, z: uint, cout: uint } { x: M, y: M, c: 0, z: M - 1, cout: 1 },
        struct { x: uint, y: uint, c: uint, z: uint, cout: uint } { x: M, y: M, c: 1, z: M, cout: 1 }
    ] {
        test("Add", add, a.x, a.y, a.c, a.z, a.cout)
        test("Add symmetric", add, a.y, a.x, a.c, a.z, a.cout)
        test("Sub", sub, a.z, a.x, a.c, a.y, a.cout)
        test("Sub symmetric", sub, a.z, a.y, a.c, a.x, a.cout)
        test("Add intrinsic", function(x: uint, y: uint, c: uint) -> (uint, uint) {
            return add(x, y, c)
        }, a.x, a.y, a.c, a.z, a.cout)
        test("Add intrinsic symmetric", function(x: uint, y: uint, c: uint) -> (uint, uint) {
            return add(x, y, c)
        }, a.y, a.x, a.c, a.z, a.cout)
        test("Sub intrinsic", function(x: uint, y: uint, c: uint) -> (uint, uint) {
            return sub(x, y, c)
        }, a.z, a.x, a.c, a.y, a.cout)
        test("Sub intrinsic symmetric", function(x: uint, y: uint, c: uint) -> (uint, uint) {
            return sub(x, y, c)
        }, a.z, a.y, a.c, a.x, a.cout)
    }
}

//go:linkname test_add_sub_uint32 math/bits.TestAddSubUint32
export function test_add_sub_uint32(mutable t: &testing::T) {
    let test = function(msg: string, f: (uint32, uint32, uint32) -> (uint32, uint32), x: uint32, y: uint32, c: uint32, z: uint32, cout: uint32) {
        let (z1, cout1) = f(x, y, c)
        if z1 != z or cout1 != cout {
            t.errorf("%s: got z:cout = %#x:%#x; want %#x:%#x", msg, z1, cout1, z, cout)
        }
    }
    for a in [
        struct { x: uint32, y: uint32, c: uint32, z: uint32, cout: uint32 } { x: 0, y: 0, c: 0, z: 0, cout: 0 },
        struct { x: uint32, y: uint32, c: uint32, z: uint32, cout: uint32 } { x: 0, y: 1, c: 0, z: 1, cout: 0 },
        struct { x: uint32, y: uint32, c: uint32, z: uint32, cout: uint32 } { x: 0, y: 0, c: 1, z: 1, cout: 0 },
        struct { x: uint32, y: uint32, c: uint32, z: uint32, cout: uint32 } { x: 0, y: 1, c: 1, z: 2, cout: 0 },
        struct { x: uint32, y: uint32, c: uint32, z: uint32, cout: uint32 } { x: 12345, y: 67890, c: 0, z: 80235, cout: 0 },
        struct { x: uint32, y: uint32, c: uint32, z: uint32, cout: uint32 } { x: 12345, y: 67890, c: 1, z: 80236, cout: 0 },
        struct { x: uint32, y: uint32, c: uint32, z: uint32, cout: uint32 } { x: M32, y: 1, c: 0, z: 0, cout: 1 },
        struct { x: uint32, y: uint32, c: uint32, z: uint32, cout: uint32 } { x: M32, y: 0, c: 1, z: 0, cout: 1 },
        struct { x: uint32, y: uint32, c: uint32, z: uint32, cout: uint32 } { x: M32, y: 1, c: 1, z: 1, cout: 1 },
        struct { x: uint32, y: uint32, c: uint32, z: uint32, cout: uint32 } { x: M32, y: M32, c: 0, z: M32 - 1, cout: 1 },
        struct { x: uint32, y: uint32, c: uint32, z: uint32, cout: uint32 } { x: M32, y: M32, c: 1, z: M32, cout: 1 }
    ] {
        test("Add32", add32, a.x, a.y, a.c, a.z, a.cout)
        test("Add32 symmetric", add32, a.y, a.x, a.c, a.z, a.cout)
        test("Sub32", sub32, a.z, a.x, a.c, a.y, a.cout)
        test("Sub32 symmetric", sub32, a.z, a.y, a.c, a.x, a.cout)
    }
}

//go:linkname test_add_sub_uint64 math/bits.TestAddSubUint64
export function test_add_sub_uint64(mutable t: &testing::T) {
    let test = function(msg: string, f: (uint64, uint64, uint64) -> (uint64, uint64), x: uint64, y: uint64, c: uint64, z: uint64, cout: uint64) {
        let (z1, cout1) = f(x, y, c)
        if z1 != z or cout1 != cout {
            t.errorf("%s: got z:cout = %#x:%#x; want %#x:%#x", msg, z1, cout1, z, cout)
        }
    }
    for a in [
        struct { x: uint64, y: uint64, c: uint64, z: uint64, cout: uint64 } { x: 0, y: 0, c: 0, z: 0, cout: 0 },
        struct { x: uint64, y: uint64, c: uint64, z: uint64, cout: uint64 } { x: 0, y: 1, c: 0, z: 1, cout: 0 },
        struct { x: uint64, y: uint64, c: uint64, z: uint64, cout: uint64 } { x: 0, y: 0, c: 1, z: 1, cout: 0 },
        struct { x: uint64, y: uint64, c: uint64, z: uint64, cout: uint64 } { x: 0, y: 1, c: 1, z: 2, cout: 0 },
        struct { x: uint64, y: uint64, c: uint64, z: uint64, cout: uint64 } { x: 12345, y: 67890, c: 0, z: 80235, cout: 0 },
        struct { x: uint64, y: uint64, c: uint64, z: uint64, cout: uint64 } { x: 12345, y: 67890, c: 1, z: 80236, cout: 0 },
        struct { x: uint64, y: uint64, c: uint64, z: uint64, cout: uint64 } { x: M64, y: 1, c: 0, z: 0, cout: 1 },
        struct { x: uint64, y: uint64, c: uint64, z: uint64, cout: uint64 } { x: M64, y: 0, c: 1, z: 0, cout: 1 },
        struct { x: uint64, y: uint64, c: uint64, z: uint64, cout: uint64 } { x: M64, y: 1, c: 1, z: 1, cout: 1 },
        struct { x: uint64, y: uint64, c: uint64, z: uint64, cout: uint64 } { x: M64, y: M64, c: 0, z: M64 - 1, cout: 1 },
        struct { x: uint64, y: uint64, c: uint64, z: uint64, cout: uint64 } { x: M64, y: M64, c: 1, z: M64, cout: 1 }
    ] {
        test("Add64", add64, a.x, a.y, a.c, a.z, a.cout)
        test("Add64 symmetric", add64, a.y, a.x, a.c, a.z, a.cout)
        test("Sub64", sub64, a.z, a.x, a.c, a.y, a.cout)
        test("Sub64 symmetric", sub64, a.z, a.y, a.c, a.x, a.cout)
        test("Add64 intrinsic", function(x: uint64, y: uint64, c: uint64) -> (uint64, uint64) {
            return add64(x, y, c)
        }, a.x, a.y, a.c, a.z, a.cout)
        test("Add64 intrinsic symmetric", function(x: uint64, y: uint64, c: uint64) -> (uint64, uint64) {
            return add64(x, y, c)
        }, a.y, a.x, a.c, a.z, a.cout)
        test("Sub64 intrinsic", function(x: uint64, y: uint64, c: uint64) -> (uint64, uint64) {
            return sub64(x, y, c)
        }, a.z, a.x, a.c, a.y, a.cout)
        test("Sub64 intrinsic symmetric", function(x: uint64, y: uint64, c: uint64) -> (uint64, uint64) {
            return sub64(x, y, c)
        }, a.z, a.y, a.c, a.x, a.cout)
    }
}

//go:linkname test_add64_overflow_panic math/bits.TestAdd64OverflowPanic
export function test_add64_overflow_panic(mutable t: &testing::T) {
    let tests: [(uint64, uint64) -> uint64] = [function(a: uint64, b: uint64) -> uint64 {
        let (x, c) = add64(a, b, 0)
        if c > 0 {
            panic("overflow")
        }
        return x
    }, function(a: uint64, b: uint64) -> uint64 {
        let (x, c) = add64(a, b, 0)
        if c != 0 {
            panic("overflow")
        }
        return x
    }, function(a: uint64, b: uint64) -> uint64 {
        let (x, c) = add64(a, b, 0)
        if c == 1 {
            panic("overflow")
        }
        return x
    }, function(a: uint64, b: uint64) -> uint64 {
        let (x, c) = add64(a, b, 0)
        if c != 1 {
            return x
        }
        panic("overflow")
    }, function(a: uint64, b: uint64) -> uint64 {
        let (x, c) = add64(a, b, 0)
        if c == 0 {
            return x
        }
        panic("overflow")
    }]
    for test in tests {
        let should_panic = function(f: () -> unit) {
            defer function() {
                {
                    let err = recover()
                    if err == nil {
                        t.fatalf("expected panic")
                    }
                }
            }()
            f()
        }
        should_panic(function() {
            test(M64, 1)
        })
        should_panic(function() {
            test(1, M64)
        })
        should_panic(function() {
            test(M64, M64)
        })
        test(M64, 0)
        test(0, 0)
        test(1, 1)
    }
}

//go:linkname test_sub64_overflow_panic math/bits.TestSub64OverflowPanic
export function test_sub64_overflow_panic(mutable t: &testing::T) {
    let tests: [(uint64, uint64) -> uint64] = [function(a: uint64, b: uint64) -> uint64 {
        let (x, c) = sub64(a, b, 0)
        if c > 0 {
            panic("overflow")
        }
        return x
    }, function(a: uint64, b: uint64) -> uint64 {
        let (x, c) = sub64(a, b, 0)
        if c != 0 {
            panic("overflow")
        }
        return x
    }, function(a: uint64, b: uint64) -> uint64 {
        let (x, c) = sub64(a, b, 0)
        if c == 1 {
            panic("overflow")
        }
        return x
    }, function(a: uint64, b: uint64) -> uint64 {
        let (x, c) = sub64(a, b, 0)
        if c != 1 {
            return x
        }
        panic("overflow")
    }, function(a: uint64, b: uint64) -> uint64 {
        let (x, c) = sub64(a, b, 0)
        if c == 0 {
            return x
        }
        panic("overflow")
    }]
    for test in tests {
        let should_panic = function(f: () -> unit) {
            defer function() {
                {
                    let err = recover()
                    if err == nil {
                        t.fatalf("expected panic")
                    }
                }
            }()
            f()
        }
        should_panic(function() {
            test(0, 1)
        })
        should_panic(function() {
            test(1, M64)
        })
        should_panic(function() {
            test(M64 - 1, M64)
        })
        test(M64, 0)
        test(0, 0)
        test(1, 1)
    }
}

//go:linkname test_mul_div math/bits.TestMulDiv
export function test_mul_div(mutable t: &testing::T) {
    let test_mul = function(msg: string, f: (uint, uint) -> (uint, uint), x: uint, y: uint, hi: uint, lo: uint) {
        let (hi1, lo1) = f(x, y)
        if hi1 != hi or lo1 != lo {
            t.errorf("%s: got hi:lo = %#x:%#x; want %#x:%#x", msg, hi1, lo1, hi, lo)
        }
    }
    let test_div = function(msg: string, f: (uint, uint, uint) -> (uint, uint), hi: uint, lo: uint, y: uint, q: uint, r: uint) {
        let (q1, r1) = f(hi, lo, y)
        if q1 != q or r1 != r {
            t.errorf("%s: got q:r = %#x:%#x; want %#x:%#x", msg, q1, r1, q, r)
        }
    }
    for a in [struct { x: uint, y: uint, hi: uint, lo: uint, r: uint } { x: 1 << (UINT_SIZE - 1), y: 2, hi: 1, lo: 0, r: 1 }, struct { x: uint, y: uint, hi: uint, lo: uint, r: uint } { x: M, y: M, hi: M - 1, lo: 1, r: 42 }] {
        test_mul("Mul", mul, a.x, a.y, a.hi, a.lo)
        test_mul("Mul symmetric", mul, a.y, a.x, a.hi, a.lo)
        test_div("Div", div, a.hi, a.lo + a.r, a.y, a.x, a.r)
        test_div("Div symmetric", div, a.hi, a.lo + a.r, a.x, a.y, a.r)
        test_mul("Mul intrinsic", function(x: uint, y: uint) -> (uint, uint) {
            return mul(x, y)
        }, a.x, a.y, a.hi, a.lo)
        test_mul("Mul intrinsic symmetric", function(x: uint, y: uint) -> (uint, uint) {
            return mul(x, y)
        }, a.y, a.x, a.hi, a.lo)
        test_div("Div intrinsic", function(hi: uint, lo: uint, y: uint) -> (uint, uint) {
            return div(hi, lo, y)
        }, a.hi, a.lo + a.r, a.y, a.x, a.r)
        test_div("Div intrinsic symmetric", function(hi: uint, lo: uint, y: uint) -> (uint, uint) {
            return div(hi, lo, y)
        }, a.hi, a.lo + a.r, a.x, a.y, a.r)
    }
}

//go:linkname test_mul_div32 math/bits.TestMulDiv32
export function test_mul_div32(mutable t: &testing::T) {
    let test_mul = function(msg: string, f: (uint32, uint32) -> (uint32, uint32), x: uint32, y: uint32, hi: uint32, lo: uint32) {
        let (hi1, lo1) = f(x, y)
        if hi1 != hi or lo1 != lo {
            t.errorf("%s: got hi:lo = %#x:%#x; want %#x:%#x", msg, hi1, lo1, hi, lo)
        }
    }
    let test_div = function(msg: string, f: (uint32, uint32, uint32) -> (uint32, uint32), hi: uint32, lo: uint32, y: uint32, q: uint32, r: uint32) {
        let (q1, r1) = f(hi, lo, y)
        if q1 != q or r1 != r {
            t.errorf("%s: got q:r = %#x:%#x; want %#x:%#x", msg, q1, r1, q, r)
        }
    }
    for a in [struct { x: uint32, y: uint32, hi: uint32, lo: uint32, r: uint32 } { x: 1 << 31, y: 2, hi: 1, lo: 0, r: 1 }, struct { x: uint32, y: uint32, hi: uint32, lo: uint32, r: uint32 } {
        x: 0xc47dfa8c,
        y: 50911,
        hi: 0x98a4,
        lo: 0x998587f4,
        r: 13,
    }, struct { x: uint32, y: uint32, hi: uint32, lo: uint32, r: uint32 } { x: M32, y: M32, hi: M32 - 1, lo: 1, r: 42 }] {
        test_mul("Mul32", mul32, a.x, a.y, a.hi, a.lo)
        test_mul("Mul32 symmetric", mul32, a.y, a.x, a.hi, a.lo)
        test_div("Div32", div32, a.hi, a.lo + a.r, a.y, a.x, a.r)
        test_div("Div32 symmetric", div32, a.hi, a.lo + a.r, a.x, a.y, a.r)
    }
}

//go:linkname test_mul_div64 math/bits.TestMulDiv64
export function test_mul_div64(mutable t: &testing::T) {
    let test_mul = function(msg: string, f: (uint64, uint64) -> (uint64, uint64), x: uint64, y: uint64, hi: uint64, lo: uint64) {
        let (hi1, lo1) = f(x, y)
        if hi1 != hi or lo1 != lo {
            t.errorf("%s: got hi:lo = %#x:%#x; want %#x:%#x", msg, hi1, lo1, hi, lo)
        }
    }
    let test_div = function(msg: string, f: (uint64, uint64, uint64) -> (uint64, uint64), hi: uint64, lo: uint64, y: uint64, q: uint64, r: uint64) {
        let (q1, r1) = f(hi, lo, y)
        if q1 != q or r1 != r {
            t.errorf("%s: got q:r = %#x:%#x; want %#x:%#x", msg, q1, r1, q, r)
        }
    }
    for a in [struct { x: uint64, y: uint64, hi: uint64, lo: uint64, r: uint64 } { x: 1 << 63, y: 2, hi: 1, lo: 0, r: 1 }, struct { x: uint64, y: uint64, hi: uint64, lo: uint64, r: uint64 } {
        x: 0x3626229738a3b9,
        y: 0xd8988a9f1cc4a61,
        hi: 0x2dd0712657fe8,
        lo: 0x9dd6a3364c358319,
        r: 13,
    }, struct { x: uint64, y: uint64, hi: uint64, lo: uint64, r: uint64 } { x: M64, y: M64, hi: M64 - 1, lo: 1, r: 42 }] {
        test_mul("Mul64", mul64, a.x, a.y, a.hi, a.lo)
        test_mul("Mul64 symmetric", mul64, a.y, a.x, a.hi, a.lo)
        test_div("Div64", div64, a.hi, a.lo + a.r, a.y, a.x, a.r)
        test_div("Div64 symmetric", div64, a.hi, a.lo + a.r, a.x, a.y, a.r)
        test_mul("Mul64 intrinsic", function(x: uint64, y: uint64) -> (uint64, uint64) {
            return mul64(x, y)
        }, a.x, a.y, a.hi, a.lo)
        test_mul("Mul64 intrinsic symmetric", function(x: uint64, y: uint64) -> (uint64, uint64) {
            return mul64(x, y)
        }, a.y, a.x, a.hi, a.lo)
        test_div("Div64 intrinsic", function(hi: uint64, lo: uint64, y: uint64) -> (uint64, uint64) {
            return div64(hi, lo, y)
        }, a.hi, a.lo + a.r, a.y, a.x, a.r)
        test_div("Div64 intrinsic symmetric", function(hi: uint64, lo: uint64, y: uint64) -> (uint64, uint64) {
            return div64(hi, lo, y)
        }, a.hi, a.lo + a.r, a.x, a.y, a.r)
    }
}

const DIV_ZERO_ERROR = "runtime error: integer divide by zero"

const OVERFLOW_ERROR = "runtime error: integer overflow"

//go:linkname test_div_panic_overflow math/bits.TestDivPanicOverflow
export function test_div_panic_overflow(mutable t: &testing::T) {
    defer function() {
        {
            let err = recover()
            if err == nil {
                t.error("Div should have panicked when y<=hi")
            } else {
                {
                    let (e, ok) = try_as<runtime::ErrorValue>(err)
                    if not ok or e.error() != OVERFLOW_ERROR {
                        t.errorf("Div expected panic: %q, got: %q ", OVERFLOW_ERROR, e.error())
                    }
                }
            }
        }
    }()
    let (q, r) = div(1, 0, 1)
    t.errorf("undefined q, r = %v, %v calculated when Div should have panicked", q, r)
}

//go:linkname test_div32_panic_overflow math/bits.TestDiv32PanicOverflow
export function test_div32_panic_overflow(mutable t: &testing::T) {
    defer function() {
        {
            let err = recover()
            if err == nil {
                t.error("Div32 should have panicked when y<=hi")
            } else {
                {
                    let (e, ok) = try_as<runtime::ErrorValue>(err)
                    if not ok or e.error() != OVERFLOW_ERROR {
                        t.errorf("Div32 expected panic: %q, got: %q ", OVERFLOW_ERROR, e.error())
                    }
                }
            }
        }
    }()
    let (q, r) = div32(1, 0, 1)
    t.errorf("undefined q, r = %v, %v calculated when Div32 should have panicked", q, r)
}

//go:linkname test_div64_panic_overflow math/bits.TestDiv64PanicOverflow
export function test_div64_panic_overflow(mutable t: &testing::T) {
    defer function() {
        {
            let err = recover()
            if err == nil {
                t.error("Div64 should have panicked when y<=hi")
            } else {
                {
                    let (e, ok) = try_as<runtime::ErrorValue>(err)
                    if not ok or e.error() != OVERFLOW_ERROR {
                        t.errorf("Div64 expected panic: %q, got: %q ", OVERFLOW_ERROR, e.error())
                    }
                }
            }
        }
    }()
    let (q, r) = div64(1, 0, 1)
    t.errorf("undefined q, r = %v, %v calculated when Div64 should have panicked", q, r)
}

//go:linkname test_div_panic_zero math/bits.TestDivPanicZero
export function test_div_panic_zero(mutable t: &testing::T) {
    defer function() {
        {
            let err = recover()
            if err == nil {
                t.error("Div should have panicked when y==0")
            } else {
                {
                    let (e, ok) = try_as<runtime::ErrorValue>(err)
                    if not ok or e.error() != DIV_ZERO_ERROR {
                        t.errorf("Div expected panic: %q, got: %q ", DIV_ZERO_ERROR, e.error())
                    }
                }
            }
        }
    }()
    let (q, r) = div(1, 1, 0)
    t.errorf("undefined q, r = %v, %v calculated when Div should have panicked", q, r)
}

//go:linkname test_div32_panic_zero math/bits.TestDiv32PanicZero
export function test_div32_panic_zero(mutable t: &testing::T) {
    defer function() {
        {
            let err = recover()
            if err == nil {
                t.error("Div32 should have panicked when y==0")
            } else {
                {
                    let (e, ok) = try_as<runtime::ErrorValue>(err)
                    if not ok or e.error() != DIV_ZERO_ERROR {
                        t.errorf("Div32 expected panic: %q, got: %q ", DIV_ZERO_ERROR, e.error())
                    }
                }
            }
        }
    }()
    let (q, r) = div32(1, 1, 0)
    t.errorf("undefined q, r = %v, %v calculated when Div32 should have panicked", q, r)
}

//go:linkname test_div64_panic_zero math/bits.TestDiv64PanicZero
export function test_div64_panic_zero(mutable t: &testing::T) {
    defer function() {
        {
            let err = recover()
            if err == nil {
                t.error("Div64 should have panicked when y==0")
            } else {
                {
                    let (e, ok) = try_as<runtime::ErrorValue>(err)
                    if not ok or e.error() != DIV_ZERO_ERROR {
                        t.errorf("Div64 expected panic: %q, got: %q ", DIV_ZERO_ERROR, e.error())
                    }
                }
            }
        }
    }()
    let (q, r) = div64(1, 1, 0)
    t.errorf("undefined q, r = %v, %v calculated when Div64 should have panicked", q, r)
}

//go:linkname test_rem32 math/bits.TestRem32
export function test_rem32(mutable t: &testing::T) {
    let hi = 510510 as uint32
    let lo = 9699690 as uint32
    let mutable y = (510510 + 1) as uint32
    {
        let mutable i = 0
        while i < 1000 {
            let r = rem32(hi, lo, y)
            let (_, r2) = div32(hi, lo, y)
            if r != r2 {
                t.errorf("Rem32(%v, %v, %v) returned %v, but Div32 returned rem %v", hi, lo, y, r, r2)
            }
            y += 13
            i += 1
        }
    }
}

//go:linkname test_rem32_overflow math/bits.TestRem32Overflow
export function test_rem32_overflow(mutable t: &testing::T) {
    let hi = 510510 as uint32
    let lo = 9699690 as uint32
    let mutable y = 7 as uint32
    {
        let mutable i = 0
        while i < 1000 {
            let r = rem32(hi, lo, y)
            let (_, r2) = div64(0, ((hi as uint64) << 32) | (lo as uint64), y as uint64)
            if r != r2 as uint32 {
                t.errorf("Rem32(%v, %v, %v) returned %v, but Div64 returned rem %v", hi, lo, y, r, r2)
            }
            y += 13
            i += 1
        }
    }
}

//go:linkname test_rem64 math/bits.TestRem64
export function test_rem64(mutable t: &testing::T) {
    let hi = 510510 as uint64
    let lo = 9699690 as uint64
    let mutable y = (510510 + 1) as uint64
    {
        let mutable i = 0
        while i < 1000 {
            let r = rem64(hi, lo, y)
            let (_, r2) = div64(hi, lo, y)
            if r != r2 {
                t.errorf("Rem64(%v, %v, %v) returned %v, but Div64 returned rem %v", hi, lo, y, r, r2)
            }
            y += 13
            i += 1
        }
    }
}

//go:linkname test_rem64_overflow math/bits.TestRem64Overflow
export function test_rem64_overflow(mutable t: &testing::T) {
    let rem64_tests: [struct { hi: uint64, lo: uint64, y: uint64, rem: uint64 }] = [struct { hi: uint64, lo: uint64, y: uint64, rem: uint64 } { hi: 42, lo: 1119, y: 42, rem: 27 }, struct { hi: uint64, lo: uint64, y: uint64, rem: uint64 } { hi: 42, lo: 1119, y: 38, rem: 9 }, struct { hi: uint64, lo: uint64, y: uint64, rem: uint64 } { hi: 42, lo: 1119, y: 26, rem: 23 }, struct { hi: uint64, lo: uint64, y: uint64, rem: uint64 } { hi: 469, lo: 0, y: 467, rem: 271 }, struct { hi: uint64, lo: uint64, y: uint64, rem: uint64 } { hi: 469, lo: 0, y: 113, rem: 58 }, struct { hi: uint64, lo: uint64, y: uint64, rem: uint64 } { hi: 111111, lo: 111111, y: 1171, rem: 803 }, struct { hi: uint64, lo: uint64, y: uint64, rem: uint64 } {
        hi: 3968194946088682615,
        lo: 3192705705065114702,
        y: 1000037,
        rem: 56067,
    }]
    for rt in rem64_tests {
        if rt.hi < rt.y {
            t.fatalf("Rem64(%v, %v, %v) is not a test with quo overflow", rt.hi, rt.lo, rt.y)
        }
        let rem = rem64(rt.hi, rt.lo, rt.y)
        if rem != rt.rem {
            t.errorf("Rem64(%v, %v, %v) returned %v, wanted %v", rt.hi, rt.lo, rt.y, rem, rt.rem)
        }
    }
}

//go:linkname benchmark_add math/bits.BenchmarkAdd
export function benchmark_add(b: &testing::B) {
    let mutable z: uint = 0
    let mutable c: uint = 0
    {
        let mutable i = 0
        while i < b.n {
            (z, c) = add(input as uint, i as uint, c)
            i += 1
        }
    }
    output = (z + c) as integer
}

//go:linkname benchmark_add32 math/bits.BenchmarkAdd32
export function benchmark_add32(b: &testing::B) {
    let mutable z: uint32 = 0
    let mutable c: uint32 = 0
    {
        let mutable i = 0
        while i < b.n {
            (z, c) = add32(input as uint32, i as uint32, c)
            i += 1
        }
    }
    output = (z + c) as integer
}

//go:linkname benchmark_add64 math/bits.BenchmarkAdd64
export function benchmark_add64(b: &testing::B) {
    let mutable z: uint64 = 0
    let mutable c: uint64 = 0
    {
        let mutable i = 0
        while i < b.n {
            (z, c) = add64(input as uint64, i as uint64, c)
            i += 1
        }
    }
    output = (z + c) as integer
}

//go:linkname benchmark_add64multiple math/bits.BenchmarkAdd64multiple
export function benchmark_add64multiple(b: &testing::B) {
    let mutable z0 = input as uint64
    let mutable z1 = input as uint64
    let mutable z2 = input as uint64
    let mutable z3 = input as uint64
    {
        let mutable i = 0
        while i < b.n {
            let mutable c: uint64 = 0
            (z0, c) = add64(z0, i as uint64, c)
            (z1, c) = add64(z1, i as uint64, c)
            (z2, c) = add64(z2, i as uint64, c)
            (z3, _) = add64(z3, i as uint64, c)
            i += 1
        }
    }
    output = (z0 + z1 + z2 + z3) as integer
}

//go:linkname benchmark_sub math/bits.BenchmarkSub
export function benchmark_sub(b: &testing::B) {
    let mutable z: uint = 0
    let mutable c: uint = 0
    {
        let mutable i = 0
        while i < b.n {
            (z, c) = sub(input as uint, i as uint, c)
            i += 1
        }
    }
    output = (z + c) as integer
}

//go:linkname benchmark_sub32 math/bits.BenchmarkSub32
export function benchmark_sub32(b: &testing::B) {
    let mutable z: uint32 = 0
    let mutable c: uint32 = 0
    {
        let mutable i = 0
        while i < b.n {
            (z, c) = sub32(input as uint32, i as uint32, c)
            i += 1
        }
    }
    output = (z + c) as integer
}

//go:linkname benchmark_sub64 math/bits.BenchmarkSub64
export function benchmark_sub64(b: &testing::B) {
    let mutable z: uint64 = 0
    let mutable c: uint64 = 0
    {
        let mutable i = 0
        while i < b.n {
            (z, c) = sub64(input as uint64, i as uint64, c)
            i += 1
        }
    }
    output = (z + c) as integer
}

//go:linkname benchmark_sub64multiple math/bits.BenchmarkSub64multiple
export function benchmark_sub64multiple(b: &testing::B) {
    let mutable z0 = input as uint64
    let mutable z1 = input as uint64
    let mutable z2 = input as uint64
    let mutable z3 = input as uint64
    {
        let mutable i = 0
        while i < b.n {
            let mutable c: uint64 = 0
            (z0, c) = sub64(z0, i as uint64, c)
            (z1, c) = sub64(z1, i as uint64, c)
            (z2, c) = sub64(z2, i as uint64, c)
            (z3, _) = sub64(z3, i as uint64, c)
            i += 1
        }
    }
    output = (z0 + z1 + z2 + z3) as integer
}

//go:linkname benchmark_mul math/bits.BenchmarkMul
export function benchmark_mul(b: &testing::B) {
    let mutable hi: uint = 0
    let mutable lo: uint = 0
    {
        let mutable i = 0
        while i < b.n {
            (hi, lo) = mul(input as uint, i as uint)
            i += 1
        }
    }
    output = (hi + lo) as integer
}

//go:linkname benchmark_mul32 math/bits.BenchmarkMul32
export function benchmark_mul32(b: &testing::B) {
    let mutable hi: uint32 = 0
    let mutable lo: uint32 = 0
    {
        let mutable i = 0
        while i < b.n {
            (hi, lo) = mul32(input as uint32, i as uint32)
            i += 1
        }
    }
    output = (hi + lo) as integer
}

//go:linkname benchmark_mul64 math/bits.BenchmarkMul64
export function benchmark_mul64(b: &testing::B) {
    let mutable hi: uint64 = 0
    let mutable lo: uint64 = 0
    {
        let mutable i = 0
        while i < b.n {
            (hi, lo) = mul64(input as uint64, i as uint64)
            i += 1
        }
    }
    output = (hi + lo) as integer
}

//go:linkname benchmark_div math/bits.BenchmarkDiv
export function benchmark_div(b: &testing::B) {
    let mutable q: uint = 0
    let mutable r: uint = 0
    {
        let mutable i = 0
        while i < b.n {
            (q, r) = div(1, i as uint, input as uint)
            i += 1
        }
    }
    output = (q + r) as integer
}

//go:linkname benchmark_div32 math/bits.BenchmarkDiv32
export function benchmark_div32(b: &testing::B) {
    let mutable q: uint32 = 0
    let mutable r: uint32 = 0
    {
        let mutable i = 0
        while i < b.n {
            (q, r) = div32(1, i as uint32, input as uint32)
            i += 1
        }
    }
    output = (q + r) as integer
}

//go:linkname benchmark_div64 math/bits.BenchmarkDiv64
export function benchmark_div64(b: &testing::B) {
    let mutable q: uint64 = 0
    let mutable r: uint64 = 0
    {
        let mutable i = 0
        while i < b.n {
            (q, r) = div64(1, i as uint64, input as uint64)
            i += 1
        }
    }
    output = (q + r) as integer
}

alias Entry = struct { nlz: integer, ntz: integer, pop: integer }

// tab contains results for all uint8 values
let mutable tab: [Entry; 256]

function init() {
    tab[0] = Entry { nlz: 8, ntz: 8, pop: 0 }
    {
        let mutable i = 1
        while i < tab.length() {
            let mutable x = i
            let mutable n = 0
            while x & 0x80 == 0 {
                n += 1
                x <<= 1
            }
            tab[i].nlz = n
            x = i
            n = 0
            while x & 1 == 0 {
                n += 1
                x >>= 1
            }
            tab[i].ntz = n
            x = i
            n = 0
            while x != 0 {
                n += (x & 1) as integer
                x >>= 1
            }
            tab[i].pop = n
            i += 1
        }
    }
}
