// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/magic_test.go
module ssa

import math.big
import testing
import unsafe as _

//go:linkname test_magic_exhaustive8 cmd/compile/internal/ssa.TestMagicExhaustive8
export function test_magic_exhaustive8(t: &testing::T) {
    test_magic_exhaustive(t, 8)
}

//go:linkname test_magic_exhaustive8_u cmd/compile/internal/ssa.TestMagicExhaustive8U
export function test_magic_exhaustive8_u(t: &testing::T) {
    test_magic_exhaustive_u(t, 8)
}

//go:linkname test_magic_exhaustive16 cmd/compile/internal/ssa.TestMagicExhaustive16
export function test_magic_exhaustive16(mutable t: &testing::T) {
    if testing::short() {
        t.skip("slow test; skipping")
    }
    test_magic_exhaustive(t, 16)
}

//go:linkname test_magic_exhaustive16_u cmd/compile/internal/ssa.TestMagicExhaustive16U
export function test_magic_exhaustive16_u(mutable t: &testing::T) {
    if testing::short() {
        t.skip("slow test; skipping")
    }
    test_magic_exhaustive_u(t, 16)
}

//go:linkname test_magic_exhaustive cmd/compile/internal/ssa.testMagicExhaustive
// exhaustive test of magic for n bits
function test_magic_exhaustive(mutable t: &testing::T, n: uint) {
    let min = -(1 as int64) << (n - 1)
    let max = (1 as int64) << (n - 1)
    {
        let mutable c = 1 as int64
        while c < max {
            if not smagic_ok(n, c) {
                c += 1
                continue
            }
            let m = smagic(n, c).m as int64
            let s = smagic(n, c).s
            {
                let mutable i = min
                while i < max {
                    let want = i / c
                    let mutable got = (i * m) >> (n + (s as uint))
                    if i < 0 {
                        got += 1
                    }
                    if want != got {
                        t.errorf("signed magic wrong for %d / %d: got %d, want %d (m=%d,s=%d)\n", i, c, got, want, m, s)
                    }
                    i += 1
                }
            }
            c += 1
        }
    }
}

//go:linkname test_magic_exhaustive_u cmd/compile/internal/ssa.testMagicExhaustiveU
function test_magic_exhaustive_u(mutable t: &testing::T, n: uint) {
    let max = (1 as uint64) << n
    {
        let mutable c = 1 as uint64
        while c < max {
            if not umagic_ok(n, c as int64) {
                c += 1
                continue
            }
            let m = umagic(n, c as int64).m
            let s = umagic(n, c as int64).s
            {
                let mutable i = 0 as uint64
                while i < max {
                    let want = i / c
                    let got = (i * (max + m)) >> (n + (s as uint))
                    if want != got {
                        t.errorf("unsigned magic wrong for %d / %d: got %d, want %d (m=%d,s=%d)\n", i, c, got, want, m, s)
                    }
                    i += 1
                }
            }
            c += 1
        }
    }
}

//go:linkname test_magic_unsigned cmd/compile/internal/ssa.TestMagicUnsigned
export function test_magic_unsigned(mutable t: &testing::T) {
    let one = (&big::Int {}).set_uint64(1)
    for n in ([uint; 4]) { 8, 16, 32, 64 } {
        let two_n = (&big::Int {}).lsh(one, n)
        let max = (&big::Int {}).sub(two_n, one)
        for c in ([uint64; 19]) { 3, 5, 6, 7, 9, 10, 11, 12, 13, 14, 15, 17, (1 << 8) - 1, (1 << 8) + 1, (1 << 16) - 1, (1 << 16) + 1, (1 << 32) - 1, (1 << 32) + 1, (1 << 64) - 1 } {
            if c >> n != 0 {
                continue
            }
            if not umagic_ok(n, c as int64) {
                t.errorf("expected n=%d c=%d to pass\n", n, c)
            }
            let m = umagic(n, c as int64).m
            let s = umagic(n, c as int64).s
            let c_1 = (&big::Int {}).set_uint64(c)
            let mutable m_1 = (&big::Int {}).set_uint64(m)
            m_1.add(m_1, two_n)
            let mutable mul_1 = (&big::Int {}).div(max, c_1)
            mul_1.mul(mul_1, c_1)
            let mul = mul_1.uint64()
            for x in ([uint64; 12]) { 0, 1, c - 1, c, c + 1, 2 * c - 1, 2 * c, 2 * c + 1, mul - 1, mul, mul + 1, ((1 as uint64) << n) - 1 } {
                let mutable x_1 = (&big::Int {}).set_uint64(x)
                if x_1.cmp(max) > 0 {
                    continue
                }
                let mutable want = (&big::Int {}).quo(x_1, c_1)
                let mutable got = (&big::Int {}).mul(x_1, m_1)
                got.rsh(got, n + (s as uint))
                if want.cmp(got) != 0 {
                    t.errorf("umagic for %d/%d n=%d doesn't work, got=%s, want %s\n", x, c, n, got, want)
                }
            }
        }
    }
}

//go:linkname test_magic_signed cmd/compile/internal/ssa.TestMagicSigned
export function test_magic_signed(mutable t: &testing::T) {
    let one = (&big::Int {}).set_int64(1)
    for n in ([uint; 4]) { 8, 16, 32, 64 } {
        let two_n_minus_one = (&big::Int {}).lsh(one, n - 1)
        let max = (&big::Int {}).sub(two_n_minus_one, one)
        let min = (&big::Int {}).neg(two_n_minus_one)
        for c in ([int64; 19]) { 3, 5, 6, 7, 9, 10, 11, 12, 13, 14, 15, 17, (1 << 7) - 1, (1 << 7) + 1, (1 << 15) - 1, (1 << 15) + 1, (1 << 31) - 1, (1 << 31) + 1, (1 << 63) - 1 } {
            if c >> (n - 1) != 0 {
                continue
            }
            if not smagic_ok(n, c) {
                t.errorf("expected n=%d c=%d to pass\n", n, c)
            }
            let m = smagic(n, c).m
            let s = smagic(n, c).s
            let c_1 = (&big::Int {}).set_int64(c)
            let m_1 = (&big::Int {}).set_uint64(m)
            let mutable mul_1 = (&big::Int {}).div(max, c_1)
            mul_1.mul(mul_1, c_1)
            let mul = mul_1.int64()
            for x in ([int64; 22]) { -1, 1, -c - 1, -c, -c + 1, c - 1, c, c + 1, -2 * c - 1, -2 * c, -2 * c + 1, 2 * c - 1, 2 * c, 2 * c + 1, -mul - 1, -mul, -mul + 1, mul - 1, mul, mul + 1, ((1 as int64) << (n - 1)) - 1, -(1 as int64) << (n - 1) } {
                let mutable x_1 = (&big::Int {}).set_int64(x)
                if x_1.cmp(min) < 0 or x_1.cmp(max) > 0 {
                    continue
                }
                let mutable want = (&big::Int {}).quo(x_1, c_1)
                let mutable got = (&big::Int {}).mul(x_1, m_1)
                got.rsh(got, n + (s as uint))
                if x < 0 {
                    got.add(got, one)
                }
                if want.cmp(got) != 0 {
                    t.errorf("smagic for %d/%d n=%d doesn't work, got=%s, want %s\n", x, c, n, got, want)
                }
            }
        }
    }
}

//go:linkname test_divisible_exhaustive_u cmd/compile/internal/ssa.testDivisibleExhaustiveU
function test_divisible_exhaustive_u(mutable t: &testing::T, n: uint) {
    let max_u = (1 as uint64) << n
    {
        let mutable c = 1 as uint64
        while c < max_u {
            if not udivisible_ok(n, c as int64) {
                c += 1
                continue
            }
            let k = udivisible(n, c as int64).k
            let m = udivisible(n, c as int64).m
            let max = udivisible(n, c as int64).max
            let mask = ~(0 as uint64) >> (64 - n)
            {
                let mutable i = 0 as uint64
                while i < max_u {
                    let want = i % c == 0
                    let mul = (i * m) & mask
                    let rot = ((mul >> (k as uint)) | (mul << (n - (k as uint)))) & mask
                    let got = rot <= max
                    if want != got {
                        t.errorf("unsigned divisible wrong for %d %% %d == 0: got %v, want %v (k=%d,m=%d,max=%d)\n", i, c, got, want, k, m, max)
                    }
                    i += 1
                }
            }
            c += 1
        }
    }
}

//go:linkname test_divisible_exhaustive8_u cmd/compile/internal/ssa.TestDivisibleExhaustive8U
export function test_divisible_exhaustive8_u(t: &testing::T) {
    test_divisible_exhaustive_u(t, 8)
}

//go:linkname test_divisible_exhaustive16_u cmd/compile/internal/ssa.TestDivisibleExhaustive16U
export function test_divisible_exhaustive16_u(mutable t: &testing::T) {
    if testing::short() {
        t.skip("slow test; skipping")
    }
    test_divisible_exhaustive_u(t, 16)
}

//go:linkname test_divisible_unsigned cmd/compile/internal/ssa.TestDivisibleUnsigned
export function test_divisible_unsigned(mutable t: &testing::T) {
    let one = (&big::Int {}).set_uint64(1)
    for n in ([uint; 4]) { 8, 16, 32, 64 } {
        let two_n = (&big::Int {}).lsh(one, n)
        let max_1 = (&big::Int {}).sub(two_n, one)
        for c in ([uint64; 19]) { 3, 5, 6, 7, 9, 10, 11, 12, 13, 14, 15, 17, (1 << 8) - 1, (1 << 8) + 1, (1 << 16) - 1, (1 << 16) + 1, (1 << 32) - 1, (1 << 32) + 1, (1 << 64) - 1 } {
            if c >> n != 0 {
                continue
            }
            if not udivisible_ok(n, c as int64) {
                t.errorf("expected n=%d c=%d to pass\n", n, c)
            }
            let k = udivisible(n, c as int64).k
            let m = udivisible(n, c as int64).m
            let max = udivisible(n, c as int64).max
            let mask = ~(0 as uint64) >> (64 - n)
            let c_1 = (&big::Int {}).set_uint64(c)
            let mutable mul_1 = (&big::Int {}).div(max_1, c_1)
            mul_1.mul(mul_1, c_1)
            let mul = mul_1.uint64()
            for x in ([uint64; 12]) { 0, 1, c - 1, c, c + 1, 2 * c - 1, 2 * c, 2 * c + 1, mul - 1, mul, mul + 1, ((1 as uint64) << n) - 1 } {
                let mutable x_1 = (&big::Int {}).set_uint64(x)
                if x_1.cmp(max_1) > 0 {
                    continue
                }
                let want = x % c == 0
                let mul = (x * m) & mask
                let rot = ((mul >> (k as uint)) | (mul << (n - (k as uint)))) & mask
                let got = rot <= max
                if want != got {
                    t.errorf("unsigned divisible wrong for %d %% %d == 0: got %v, want %v (k=%d,m=%d,max=%d)\n", x, c, got, want, k, m, max)
                }
            }
        }
    }
}

//go:linkname test_divisible_exhaustive cmd/compile/internal/ssa.testDivisibleExhaustive
function test_divisible_exhaustive(mutable t: &testing::T, n: uint) {
    let min_i = -(1 as int64) << (n - 1)
    let max_i = (1 as int64) << (n - 1)
    {
        let mutable c = 1 as int64
        while c < max_i {
            if not sdivisible_ok(n, c) {
                c += 1
                continue
            }
            let k = sdivisible(n, c).k
            let m = sdivisible(n, c).m
            let a = sdivisible(n, c).a
            let max = sdivisible(n, c).max
            let mask = ~(0 as uint64) >> (64 - n)
            {
                let mutable i = min_i
                while i < max_i {
                    let want = i % c == 0
                    let mul = ((i as uint64) * m + a) & mask
                    let rot = ((mul >> (k as uint)) | (mul << (n - (k as uint)))) & mask
                    let got = rot <= max
                    if want != got {
                        t.errorf("signed divisible wrong for %d %% %d == 0: got %v, want %v (k=%d,m=%d,a=%d,max=%d)\n", i, c, got, want, k, m, a, max)
                    }
                    i += 1
                }
            }
            c += 1
        }
    }
}

//go:linkname test_divisible_exhaustive8 cmd/compile/internal/ssa.TestDivisibleExhaustive8
export function test_divisible_exhaustive8(t: &testing::T) {
    test_divisible_exhaustive(t, 8)
}

//go:linkname test_divisible_exhaustive16 cmd/compile/internal/ssa.TestDivisibleExhaustive16
export function test_divisible_exhaustive16(mutable t: &testing::T) {
    if testing::short() {
        t.skip("slow test; skipping")
    }
    test_divisible_exhaustive(t, 16)
}

//go:linkname test_divisible_signed cmd/compile/internal/ssa.TestDivisibleSigned
export function test_divisible_signed(mutable t: &testing::T) {
    let one = (&big::Int {}).set_int64(1)
    for n in ([uint; 4]) { 8, 16, 32, 64 } {
        let two_n_minus_one = (&big::Int {}).lsh(one, n - 1)
        let max_1 = (&big::Int {}).sub(two_n_minus_one, one)
        let min = (&big::Int {}).neg(two_n_minus_one)
        for c in ([int64; 19]) { 3, 5, 6, 7, 9, 10, 11, 12, 13, 14, 15, 17, (1 << 7) - 1, (1 << 7) + 1, (1 << 15) - 1, (1 << 15) + 1, (1 << 31) - 1, (1 << 31) + 1, (1 << 63) - 1 } {
            if c >> (n - 1) != 0 {
                continue
            }
            if not sdivisible_ok(n, c) {
                t.errorf("expected n=%d c=%d to pass\n", n, c)
            }
            let k = sdivisible(n, c).k
            let m = sdivisible(n, c).m
            let a = sdivisible(n, c).a
            let max = sdivisible(n, c).max
            let mask = ~(0 as uint64) >> (64 - n)
            let c_1 = (&big::Int {}).set_int64(c)
            let mutable mul_1 = (&big::Int {}).div(max_1, c_1)
            mul_1.mul(mul_1, c_1)
            let mul = mul_1.int64()
            for x in ([int64; 22]) { -1, 1, -c - 1, -c, -c + 1, c - 1, c, c + 1, -2 * c - 1, -2 * c, -2 * c + 1, 2 * c - 1, 2 * c, 2 * c + 1, -mul - 1, -mul, -mul + 1, mul - 1, mul, mul + 1, ((1 as int64) << (n - 1)) - 1, -(1 as int64) << (n - 1) } {
                let mutable x_1 = (&big::Int {}).set_int64(x)
                if x_1.cmp(min) < 0 or x_1.cmp(max_1) > 0 {
                    continue
                }
                let want = x % c == 0
                let mul = ((x as uint64) * m + a) & mask
                let rot = ((mul >> (k as uint)) | (mul << (n - (k as uint)))) & mask
                let got = rot <= max
                if want != got {
                    t.errorf("signed divisible wrong for %d %% %d == 0: got %v, want %v (k=%d,m=%d,a=%d,max=%d)\n", x, c, got, want, k, m, a, max)
                }
            }
        }
    }
}
