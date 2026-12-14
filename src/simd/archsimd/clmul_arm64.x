// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.simd

// Translated from go1.27.5 src/simd/archsimd/clmul_arm64.go
module archsimd

// Uint64x2.carryless_multiply_even computes the carryless
// multiplications of selected even halves of the elements of x and y.
// A carryless multiplication uses bitwise XOR instead of
// add-with-carry, for example (in base two):
// 11 * 11 = 11 * (10 ^ 1) = (11 * 10) ^ (11 * 1) = 110 ^ 11 = 101
// This also models multiplication of polynomials with coefficients
// from GF(2) -- 11 * 11 models (x+1)*(x+1) = x**2 + (1^1)x + 1 =
// x**2 + 0x + 1 = x**2 + 1 modeled by 101.  (Note that "+" adds
// polynomial terms, but coefficients "add" with XOR.)
// Asm: PMULL, CPU Feature: PMULL
export function (x: Uint64x2).carryless_multiply_even(y: Uint64x2) -> Uint64x2 {
    return x.carryless_multiply_widen_lo(y)
}

// Uint64x2.carryless_multiply_odd computes the carryless
// multiplications of selected odd halves of the elements of x and y.
// A carryless multiplication uses bitwise XOR instead of
// add-with-carry, for example (in base two):
// 11 * 11 = 11 * (10 ^ 1) = (11 * 10) ^ (11 * 1) = 110 ^ 11 = 101
// This also models multiplication of polynomials with coefficients
// from GF(2) -- 11 * 11 models (x+1)*(x+1) = x**2 + (1^1)x + 1 =
// x**2 + 0x + 1 = x**2 + 1 modeled by 101.  (Note that "+" adds
// polynomial terms, but coefficients "add" with XOR.)
// Asm: PMULL, CPU Feature: PMULL
export function (x: Uint64x2).carryless_multiply_odd(y: Uint64x2) -> Uint64x2 {
    return x.hi_to_lo().carryless_multiply_widen_lo(y.hi_to_lo())
}

// Uint64x2.carryless_multiply_odd_even computes the carryless
// multiplications of selected odd half of x's elements and even half of y's elements.
// A carryless multiplication uses bitwise XOR instead of
// add-with-carry, for example (in base two):
// 11 * 11 = 11 * (10 ^ 1) = (11 * 10) ^ (11 * 1) = 110 ^ 11 = 101
// This also models multiplication of polynomials with coefficients
// from GF(2) -- 11 * 11 models (x+1)*(x+1) = x**2 + (1^1)x + 1 =
// x**2 + 0x + 1 = x**2 + 1 modeled by 101.  (Note that "+" adds
// polynomial terms, but coefficients "add" with XOR.)
// Asm: PMULL, CPU Feature: PMULL
export function (x: Uint64x2).carryless_multiply_odd_even(y: Uint64x2) -> Uint64x2 {
    return x.hi_to_lo().carryless_multiply_widen_lo(y)
}

// Uint64x2.carryless_multiply_even_odd computes the carryless
// multiplications of selected even half of x's elements and odd half of y's elements.
// A carryless multiplication uses bitwise XOR instead of
// add-with-carry, for example (in base two):
// 11 * 11 = 11 * (10 ^ 1) = (11 * 10) ^ (11 * 1) = 110 ^ 11 = 101
// This also models multiplication of polynomials with coefficients
// from GF(2) -- 11 * 11 models (x+1)*(x+1) = x**2 + (1^1)x + 1 =
// x**2 + 0x + 1 = x**2 + 1 modeled by 101.  (Note that "+" adds
// polynomial terms, but coefficients "add" with XOR.)
// Asm: PMULL, CPU Feature: PMULL
export function (x: Uint64x2).carryless_multiply_even_odd(y: Uint64x2) -> Uint64x2 {
    return x.carryless_multiply_widen_lo(y.hi_to_lo())
}
