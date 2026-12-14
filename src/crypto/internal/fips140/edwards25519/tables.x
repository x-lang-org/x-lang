// Copyright (c) 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/edwards25519/tables.go
module edwards25519

import crypto.internal.constanttime

// A dynamic lookup table for variable-base, constant-time scalar muls.
struct ProjLookupTable {
    points: [ProjCached; 8],
}

// A precomputed lookup table for fixed-base, constant-time scalar muls.
struct AffineLookupTable {
    points: [AffineCached; 8],
}

// A dynamic lookup table for variable-base, variable-time scalar muls.
struct NafLookupTable5 {
    points: [ProjCached; 8],
}

// A precomputed lookup table for fixed-base, variable-time scalar muls.
struct NafLookupTable8 {
    points: [AffineCached; 64],
}

// Builds a lookup table at runtime. Fast.
export function (mutable v: &ProjLookupTable).from_p3(q: &Point) {
    v.points[0].from_p3(q)
    let mutable tmp_p3 = Point {}
    let mutable tmp_p1x_p1 = ProjP1xP1 {}
    {
        let mutable i = 0
        while i < 7 {
            v.points[i + 1].from_p3(tmp_p3.from_p1x_p1(tmp_p1x_p1.add(q, &v.points[i])))
            i += 1
        }
    }
}

// This is not optimised for speed; fixed-base tables should be precomputed.
export function (mutable v: &AffineLookupTable).from_p3(q: &Point) {
    v.points[0].from_p3(q)
    let mutable tmp_p3 = Point {}
    let mutable tmp_p1x_p1 = ProjP1xP1 {}
    {
        let mutable i = 0
        while i < 7 {
            v.points[i + 1].from_p3(tmp_p3.from_p1x_p1(tmp_p1x_p1.add_affine(q, &v.points[i])))
            i += 1
        }
    }
}

// Builds a lookup table at runtime. Fast.
export function (mutable v: &NafLookupTable5).from_p3(q: &Point) {
    v.points[0].from_p3(q)
    let mutable q2 = Point {}
    q2.add(q, q)
    let mutable tmp_p3 = Point {}
    let mutable tmp_p1x_p1 = ProjP1xP1 {}
    {
        let mutable i = 0
        while i < 7 {
            v.points[i + 1].from_p3(tmp_p3.from_p1x_p1(tmp_p1x_p1.add(&q2, &v.points[i])))
            i += 1
        }
    }
}

// This is not optimised for speed; fixed-base tables should be precomputed.
export function (mutable v: &NafLookupTable8).from_p3(q: &Point) {
    v.points[0].from_p3(q)
    let mutable q2 = Point {}
    q2.add(q, q)
    let mutable tmp_p3 = Point {}
    let mutable tmp_p1x_p1 = ProjP1xP1 {}
    {
        let mutable i = 0
        while i < 63 {
            v.points[i + 1].from_p3(tmp_p3.from_p1x_p1(tmp_p1x_p1.add_affine(&q2, &v.points[i])))
            i += 1
        }
    }
}

// Set dest to x*Q, where -8 <= x <= 8, in constant time.
export function (mutable v: &ProjLookupTable).select_into(mutable dest: &ProjCached, x: int8) {
    let xmask = x >> 7
    let xabs = ((x + xmask) ^ xmask) as uint8
    dest.zero()
    {
        let mutable j = 1
        while j <= 8 {
            let cond = constanttime::byte_eq(xabs, j as uint8)
            dest.select(&v.points[j - 1], dest, cond)
            j += 1
        }
    }
    dest.cond_neg((xmask & 1) as integer)
}

// Set dest to x*Q, where -8 <= x <= 8, in constant time.
export function (mutable v: &AffineLookupTable).select_into(mutable dest: &AffineCached, x: int8) {
    let xmask = x >> 7
    let xabs = ((x + xmask) ^ xmask) as uint8
    dest.zero()
    {
        let mutable j = 1
        while j <= 8 {
            let cond = constanttime::byte_eq(xabs, j as uint8)
            dest.select(&v.points[j - 1], dest, cond)
            j += 1
        }
    }
    dest.cond_neg((xmask & 1) as integer)
}

// Given odd x with 0 < x < 2^4, return x*Q (in variable time).
export function (v: &NafLookupTable5).select_into(mutable dest: &ProjCached, x: int8) {
    *dest = v.points[x / 2]
}

// Given odd x with 0 < x < 2^7, return x*Q (in variable time).
export function (v: &NafLookupTable8).select_into(mutable dest: &AffineCached, x: int8) {
    *dest = v.points[x / 2]
}
