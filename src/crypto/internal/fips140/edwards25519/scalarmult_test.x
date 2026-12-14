// Copyright (c) 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/edwards25519/scalarmult_test.go
module edwards25519

import testing
import testing.quick

// a random scalar generated using dalek.
let mutable dalek_scalar

// the above, times the edwards25519 basepoint.
let mutable dalek_scalar_basepoint

export function test_scalar_mult_small_scalars(mutable t: &testing::T) {
    let mutable z = Scalar {}
    let mutable p = Point {}
    p.scalar_mult(&z, b)
    if i.equal(&p) != 1 {
        t.common.error("0*B != 0")
    }
    check_on_curve(t, &p)
    let (sc_eight, _) = (&Scalar {}).set_canonical_bytes([1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
    p.scalar_mult(sc_eight, b)
    if b.equal(&p) != 1 {
        t.common.error("1*B != 1")
    }
    check_on_curve(t, &p)
}

export function test_scalar_mult_vs_dalek(mutable t: &testing::T) {
    let mutable p = Point {}
    p.scalar_mult(dalek_scalar, b)
    if dalek_scalar_basepoint.equal(&p) != 1 {
        t.common.error("Scalar mul does not match dalek")
    }
    check_on_curve(t, &p)
}

export function test_base_mult_vs_dalek(mutable t: &testing::T) {
    let mutable p = Point {}
    p.scalar_base_mult(dalek_scalar)
    if dalek_scalar_basepoint.equal(&p) != 1 {
        t.common.error("Scalar mul does not match dalek")
    }
    check_on_curve(t, &p)
}

export function test_var_time_double_base_mult_vs_dalek(mutable t: &testing::T) {
    let mutable p = Point {}
    let mutable z = Scalar {}
    p.var_time_double_scalar_base_mult(dalek_scalar, b, &z)
    if dalek_scalar_basepoint.equal(&p) != 1 {
        t.common.error("VarTimeDoubleScalarBaseMult fails with b=0")
    }
    check_on_curve(t, &p)
    p.var_time_double_scalar_base_mult(&z, b, dalek_scalar)
    if dalek_scalar_basepoint.equal(&p) != 1 {
        t.common.error("VarTimeDoubleScalarBaseMult fails with a=0")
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
            t.common.error(err)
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
            t.common.error(err)
        }
    }
}

export function test_basepoint_table_generation(mutable t: &testing::T) {
    let basepoint_table = basepoint_table()
    let mutable tmp1 = &ProjP1xP1 {}
    let mutable tmp2 = &ProjP2 {}
    let mutable tmp3 = &Point {}
    tmp3.set(b)
    let mutable table = ([AffineLookupTable])::with_length(32)
    {
        let mutable i = 0
        while i < 32 {
            table[i].from_p3(tmp3)
            if table[i] != basepoint_table[i] {
                t.common.errorf("Basepoint table %d does not match", i)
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
            t.common.error(err)
        }
    }
}

export function test_basepoint_naf_table_generation(mutable t: &testing::T) {
    let mutable table = NafLookupTable8 {}
    table.from_p3(b)
    if table != *basepoint_naf_table() {
        t.common.error("BasepointNafTable does not match")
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
            t.common.error(err)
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

export function benchmark_scalar_mult(b: &testing::B) {
    let mutable p = Point {}
    {
        let mutable i = 0
        while i < b.n {
            p.scalar_mult(dalek_scalar, b)
            i += 1
        }
    }
}

export function benchmark_var_time_double_scalar_base_mult(b: &testing::B) {
    let mutable p = Point {}
    {
        let mutable i = 0
        while i < b.n {
            p.var_time_double_scalar_base_mult(dalek_scalar, b, dalek_scalar)
            i += 1
        }
    }
}
