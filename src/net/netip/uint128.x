// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/netip/uint128.go
module netip

import math.bits

// Uint128 represents a uint128 using two uint64s.
// When the methods below mention a bit number, bit 0 is the most
// significant bit (in hi) and bit 127 is the lowest (lo&1).
struct Uint128 {
    hi: uint64,
    lo: uint64,
}

// mask6 returns a uint128 bitmask with the topmost n bits of a
// 128-bit number.
function mask6(n: integer) -> Uint128 {
    return Uint128 { hi: ~(~(0 as uint64) >> n), lo: ~(0 as uint64) << (128 - n) }
}

// Uint128.is_zero reports whether u == 0.
// It's faster than u == (uint128{}) because the compiler (as of Go
// 1.15/1.16b1) doesn't do this trick and instead inserts a branch in
// its eq alg's generated code.
function (u: Uint128).is_zero() -> boolean {
    return u.hi | u.lo == 0
}

// Uint128.and returns the bitwise AND of u and m (u&m).
function (u: Uint128).and(m: Uint128) -> Uint128 {
    return Uint128 { hi: u.hi & m.hi, lo: u.lo & m.lo }
}

// Uint128.xor returns the bitwise XOR of u and m (u^m).
function (u: Uint128).xor(m: Uint128) -> Uint128 {
    return Uint128 { hi: u.hi ^ m.hi, lo: u.lo ^ m.lo }
}

// Uint128.or returns the bitwise OR of u and m (u|m).
function (u: Uint128).or(m: Uint128) -> Uint128 {
    return Uint128 { hi: u.hi | m.hi, lo: u.lo | m.lo }
}

// Uint128.not returns the bitwise NOT of u.
function (u: Uint128).not() -> Uint128 {
    return Uint128 { hi: ~u.hi, lo: ~u.lo }
}

// Uint128.sub_one returns u - 1.
function (u: Uint128).sub_one() -> Uint128 {
    let (lo, borrow) = bits::sub64(u.lo, 1, 0)
    return Uint128 { hi: u.hi - borrow, lo: lo }
}

// Uint128.add_one returns u + 1.
function (u: Uint128).add_one() -> Uint128 {
    let (lo, carry) = bits::add64(u.lo, 1, 0)
    return Uint128 { hi: u.hi + carry, lo: lo }
}

// Uint128.halves returns the two uint64 halves of the uint128.
// Logically, think of it as returning two uint64s.
// It only returns pointers for inlining reasons on 32-bit platforms.
function (mutable u: &Uint128).halves() -> [&uint64; 2] {
    return ([&uint64; 2]) { &u.hi, &u.lo }
}

// Uint128.bits_set_from returns a copy of u with the given bit
// and all subsequent ones set.
function (u: Uint128).bits_set_from(bit: uint8) -> Uint128 {
    return u.or(mask6(bit as integer).not())
}

// Uint128.bits_cleared_from returns a copy of u with the given bit
// and all subsequent ones cleared.
function (u: Uint128).bits_cleared_from(bit: uint8) -> Uint128 {
    return u.and(mask6(bit as integer))
}
