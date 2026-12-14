// Copyright (c) 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/edwards25519/scalarmult.go
module edwards25519

import sync

// basepoint_table is a set of 32 affineLookupTables, where table i is generated
// from 256i * basepoint. It is precomputed the first time it's used.
function basepoint_table() -> &[AffineLookupTable; 32] {
    basepoint_table_precomp.init_once.do(function() {
        let mutable p = new_generator_point()
        {
            let mutable i = 0
            while i < 32 {
                basepoint_table_precomp.table[i].from_p3(p)
                {
                    let mutable j = 0
                    while j < 8 {
                        p.add(p, p)
                        j += 1
                    }
                }
                i += 1
            }
        }
    })
    return &basepoint_table_precomp.table
}

let mutable basepoint_table_precomp: struct { table: [AffineLookupTable; 32], init_once: sync::Once }

// Point.scalar_base_mult sets v = x * B, where B is the canonical generator, and
// returns v.
// The scalar multiplication is done in constant time.
export function (mutable v: &Point).scalar_base_mult(mutable x: &Scalar) -> &Point {
    let mutable basepoint_table_1 = basepoint_table()
    let digits = x.signed_radix16()
    let multiple = &AffineCached {}
    let mutable tmp1 = &ProjP1xP1 {}
    let mutable tmp2 = &ProjP2 {}
    v.set(new_identity_point())
    {
        let mutable i = 1
        while i < 64 {
            basepoint_table_1[i / 2].select_into(multiple, digits[i])
            tmp1.add_affine(v, multiple)
            v.from_p1x_p1(tmp1)
            i += 2
        }
    }
    tmp2.from_p3(v)
    tmp1.double(tmp2)
    tmp2.from_p1x_p1(tmp1)
    tmp1.double(tmp2)
    tmp2.from_p1x_p1(tmp1)
    tmp1.double(tmp2)
    tmp2.from_p1x_p1(tmp1)
    tmp1.double(tmp2)
    v.from_p1x_p1(tmp1)
    {
        let mutable i = 0
        while i < 64 {
            basepoint_table_1[i / 2].select_into(multiple, digits[i])
            tmp1.add_affine(v, multiple)
            v.from_p1x_p1(tmp1)
            i += 2
        }
    }
    return v
}

// Point.scalar_mult sets v = x * q, and returns v.
// The scalar multiplication is done in constant time.
export function (mutable v: &Point).scalar_mult(mutable x: &Scalar, q: &Point) -> &Point {
    check_initialized(q)
    let mutable table = ProjLookupTable {}
    table.from_p3(q)
    let digits = x.signed_radix16()
    let multiple = &ProjCached {}
    let mutable tmp1 = &ProjP1xP1 {}
    let mutable tmp2 = &ProjP2 {}
    table.select_into(multiple, digits[63])
    v.set(new_identity_point())
    tmp1.add(v, multiple)
    {
        let mutable i = 62
        while i >= 0 {
            tmp2.from_p1x_p1(tmp1)
            tmp1.double(tmp2)
            tmp2.from_p1x_p1(tmp1)
            tmp1.double(tmp2)
            tmp2.from_p1x_p1(tmp1)
            tmp1.double(tmp2)
            tmp2.from_p1x_p1(tmp1)
            tmp1.double(tmp2)
            v.from_p1x_p1(tmp1)
            table.select_into(multiple, digits[i])
            tmp1.add(v, multiple)
            i -= 1
        }
    }
    v.from_p1x_p1(tmp1)
    return v
}

// basepoint_naf_table is the nafLookupTable8 for the basepoint.
// It is precomputed the first time it's used.
function basepoint_naf_table() -> &NafLookupTable8 {
    basepoint_naf_table_precomp.init_once.do(function() {
        basepoint_naf_table_precomp.table.from_p3(new_generator_point())
    })
    return &basepoint_naf_table_precomp.table
}

let mutable basepoint_naf_table_precomp: struct { table: NafLookupTable8, init_once: sync::Once }

// Point.var_time_double_scalar_base_mult sets v = a * A + b * B, where B is the canonical
// generator, and returns v.
// Execution time depends on the inputs.
export function (mutable v: &Point).var_time_double_scalar_base_mult(mutable a: &Scalar, a_1: &Point, mutable b: &Scalar) -> &Point {
    check_initialized(a_1)
    let mutable basepoint_naf_table_1 = basepoint_naf_table()
    let mutable a_table = NafLookupTable5 {}
    a_table.from_p3(a_1)
    let a_naf = a.non_adjacent_form(5)
    let b_naf = b.non_adjacent_form(8)
    let mutable i = 255
    while i >= 0 {
        if a_naf[i] != 0 or b_naf[i] != 0 {
            break
        }
        i -= 1
    }
    let mult_a = &ProjCached {}
    let mult_b = &AffineCached {}
    let mutable tmp1 = &ProjP1xP1 {}
    let mutable tmp2 = &ProjP2 {}
    tmp2.zero()
    while i >= 0 {
        tmp1.double(tmp2)
        if a_naf[i] > 0 {
            v.from_p1x_p1(tmp1)
            a_table.select_into(mult_a, a_naf[i])
            tmp1.add(v, mult_a)
        } else if a_naf[i] < 0 {
            v.from_p1x_p1(tmp1)
            a_table.select_into(mult_a, -a_naf[i])
            tmp1.sub(v, mult_a)
        }
        if b_naf[i] > 0 {
            v.from_p1x_p1(tmp1)
            basepoint_naf_table_1.select_into(mult_b, b_naf[i])
            tmp1.add_affine(v, mult_b)
        } else if b_naf[i] < 0 {
            v.from_p1x_p1(tmp1)
            basepoint_naf_table_1.select_into(mult_b, -b_naf[i])
            tmp1.sub_affine(v, mult_b)
        }
        tmp2.from_p1x_p1(tmp1)
        i -= 1
    }
    v.from_p2(tmp2)
    return v
}
