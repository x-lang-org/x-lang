// Copyright (c) 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/crypto/internal/fips140/edwards25519/scalarmult_test.x
module edwards25519

import testing
import testing.quick

// a random scalar generated using dalek.
let (dalek_scalar, _) = (&Scalar {}).set_canonical_bytes([
    219, 106, 114, 9, 174, 249, 155, 89, 69, 203, 201, 93, 92, 116, 234, 187, 78, 115, 103,
    172, 182, 98, 62, 103, 187, 136, 13, 100, 248, 110, 12, 4
])

// the above, times the edwards25519 basepoint.
let (mutable dalek_scalar_basepoint, _) = (&Point {}).set_bytes([
    0xf4, 0xef, 0x7c, 0xa, 0x34, 0x55, 0x7b, 0x9f, 0x72, 0x3b, 0xb6, 0x1e, 0xf9, 0x46, 0x9,
    0x91, 0x1c, 0xb9, 0xc0, 0x6c, 0x17, 0x28, 0x2d, 0x8b, 0x43, 0x2b, 0x5, 0x18, 0x6a, 0x54,
    0x3e, 0x48
])

export function test_scalar_mult_small_scalars(mutable t: &testing::T) {
    let mutable z = Scalar {}
    let mutable p = Point {}
    p.scalar_mult(&z, b)
    if i.equal(&p) != 1 {
        t.error("0*B != 0")
    }
    check_on_curve(t, &p)
    let (sc_eight, _) = (&Scalar {}).set_canonical_bytes([1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
    p.scalar_mult(sc_eight, b)
    if b.equal(&p) != 1 {
        t.error("1*B != 1")
    }
    check_on_curve(t, &p)
}

export function test_scalar_mult_vs_dalek(mutable t: &testing::T) {
    let mutable p = Point {}
    p.scalar_mult(dalek_scalar, b)
    if dalek_scalar_basepoint.equal(&p) != 1 {
        t.error("Scalar mul does not match dalek")
    }
    check_on_curve(t, &p)
}

export function test_base_mult_vs_dalek(mutable t: &testing::T) {
    let mutable p = Point {}
    p.scalar_base_mult(dalek_scalar)
    if dalek_scalar_basepoint.equal(&p) != 1 {
        t.error("Scalar mul does not match dalek")
    }
    check_on_curve(t, &p)
}

export function test_var_time_double_base_mult_vs_dalek(mutable t: &testing::T) {
    let mutable p = Point {}
    let mutable z = Scalar {}
    p.var_time_double_scalar_base_mult(dalek_scalar, b, &z)
    if dalek_scalar_basepoint.equal(&p) != 1 {
        t.error("VarTimeDoubleScalarBaseMult fails with b=0")
    }
    check_on_curve(t, &p)
    p.var_time_double_scalar_base_mult(&z, b, dalek_scalar)
    if dalek_scalar_basepoint.equal(&p) != 1 {
        t.error("VarTimeDoubleScalarBaseMult fails with a=0")
    }
    check_on_curve(t, &p)
}

export function test_scalar_mult_distributes_over_add(mutable t: &testing::T) {
    let scalar_mult_distributes_over_add = function(mutable x: Scalar, mutable y: Scalar) -> boolean {
        let mutable z = Scalar {}
        z.add(&x, &y)
        let mutable p = Point {}
        let mutable q = Point {}
        let mutable r = Point {}
        let mutable check = Point {}
        p.scalar_mult(&x, b)
        q.scalar_mult(&y, b)
        r.scalar_mult(&z, b)
        check.add(&p, &q)
        check_on_curve(t, &p, &q, &r, &check)
        return check.equal(&r) == 1
    }
    {
        let err = quick::check(scalar_mult_distributes_over_add, quick_check_config(32))
        if err != nil {
            t.error(err)
        }
    }
}

export function test_scalar_mult_non_identity_point(mutable t: &testing::T) {
    let scalar_mult_non_identity_point = function(mutable x: Scalar) -> boolean {
        let mutable p = Point {}
        let mutable q = Point {}
        p.set(b)
        q.set(b)
        p.scalar_mult(&x, b)
        q.scalar_base_mult(&x)
        check_on_curve(t, &p, &q)
        return p.equal(&q) == 1
    }
    {
        let err = quick::check(scalar_mult_non_identity_point, quick_check_config(32))
        if err != nil {
            t.error(err)
        }
    }
}

export function test_basepoint_table_generation(mutable t: &testing::T) {
    let basepoint_table_1 = basepoint_table()
    let mutable tmp1 = &ProjP1xP1 {}
    let mutable tmp2 = &ProjP2 {}
    let mutable tmp3 = &Point {}
    tmp3.set(b)
    let mutable table = ([AffineLookupTable])::with_length(32)
    {
        let mutable i = 0
        while i < 32 {
            table[i].from_p3(tmp3)
            if table[i] != basepoint_table_1[i] {
                t.errorf("Basepoint table %d does not match", i)
            }
            tmp2.from_p3(tmp3)
            {
                let mutable j = 0
                while j < 7 {
                    tmp1.double(tmp2)
                    tmp2.from_p1x_p1(tmp1)
                    j += 1
                }
            }
            tmp1.double(tmp2)
            tmp3.from_p1x_p1(tmp1)
            check_on_curve(t, tmp3)
            i += 1
        }
    }
}

export function test_scalar_mult_matches_base_mult(mutable t: &testing::T) {
    let scalar_mult_matches_base_mult = function(mutable x: Scalar) -> boolean {
        let mutable p = Point {}
        let mutable q = Point {}
        p.scalar_mult(&x, b)
        q.scalar_base_mult(&x)
        check_on_curve(t, &p, &q)
        return p.equal(&q) == 1
    }
    {
        let err = quick::check(scalar_mult_matches_base_mult, quick_check_config(32))
        if err != nil {
            t.error(err)
        }
    }
}

export function test_basepoint_naf_table_generation(mutable t: &testing::T) {
    let mutable table = NafLookupTable8 {}
    table.from_p3(b)
    if table != *basepoint_naf_table() {
        t.error("BasepointNafTable does not match")
    }
}

export function test_var_time_double_base_mult_matches_base_mult(mutable t: &testing::T) {
    let var_time_double_base_mult_matches_base_mult = function(mutable x: Scalar, mutable y: Scalar) -> boolean {
        let mutable p = Point {}
        let mutable q1 = Point {}
        let mutable q2 = Point {}
        let mutable check = Point {}
        p.var_time_double_scalar_base_mult(&x, b, &y)
        q1.scalar_base_mult(&x)
        q2.scalar_base_mult(&y)
        check.add(&q1, &q2)
        check_on_curve(t, &p, &check, &q1, &q2)
        return p.equal(&check) == 1
    }
    {
        let err = quick::check(var_time_double_base_mult_matches_base_mult, quick_check_config(32))
        if err != nil {
            t.error(err)
        }
    }
}

export function benchmark_scalar_base_mult(b: &testing::B) {
    let mutable p = Point {}
    {
        let mutable i = 0
        while i < b.n {
            p.scalar_base_mult(dalek_scalar)
            i += 1
        }
    }
}

export function benchmark_scalar_mult(b_1: &testing::B) {
    let mutable p = Point {}
    {
        let mutable i = 0
        while i < b_1.n {
            p.scalar_mult(dalek_scalar, b)
            i += 1
        }
    }
}

export function benchmark_var_time_double_scalar_base_mult(b_1: &testing::B) {
    let mutable p = Point {}
    {
        let mutable i = 0
        while i < b_1.n {
            p.var_time_double_scalar_base_mult(dalek_scalar, b, dalek_scalar)
            i += 1
        }
    }
}
