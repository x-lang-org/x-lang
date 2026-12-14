// Copyright (c) 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/edwards25519/tables_test.go
module edwards25519

import testing

export function test_proj_lookup_table(mutable t: &testing::T) {
    let mutable table = ProjLookupTable {}
    table.from_p3(b)
    let mutable tmp1 = ProjCached {}
    let mutable tmp2 = ProjCached {}
    let mutable tmp3 = ProjCached {}
    table.select_into(&tmp1, 6)
    table.select_into(&tmp2, -2)
    table.select_into(&tmp3, -4)
    let mutable acc_p1x_p1 = ProjP1xP1 {}
    let mutable acc_p3 = new_identity_point()
    acc_p1x_p1.add(acc_p3, &tmp1)
    acc_p3.from_p1x_p1(&acc_p1x_p1)
    acc_p1x_p1.add(acc_p3, &tmp2)
    acc_p3.from_p1x_p1(&acc_p1x_p1)
    acc_p1x_p1.add(acc_p3, &tmp3)
    acc_p3.from_p1x_p1(&acc_p1x_p1)
    if acc_p3.equal(i) != 1 {
        t.common.errorf("Consistency check on ProjLookupTable.SelectInto failed!  %x %x %x", tmp1, tmp2, tmp3)
    }
}

export function test_affine_lookup_table(mutable t: &testing::T) {
    let mutable table = AffineLookupTable {}
    table.from_p3(b)
    let mutable tmp1 = AffineCached {}
    let mutable tmp2 = AffineCached {}
    let mutable tmp3 = AffineCached {}
    table.select_into(&tmp1, 3)
    table.select_into(&tmp2, -7)
    table.select_into(&tmp3, 4)
    let mutable acc_p1x_p1 = ProjP1xP1 {}
    let mutable acc_p3 = new_identity_point()
    acc_p1x_p1.add_affine(acc_p3, &tmp1)
    acc_p3.from_p1x_p1(&acc_p1x_p1)
    acc_p1x_p1.add_affine(acc_p3, &tmp2)
    acc_p3.from_p1x_p1(&acc_p1x_p1)
    acc_p1x_p1.add_affine(acc_p3, &tmp3)
    acc_p3.from_p1x_p1(&acc_p1x_p1)
    if acc_p3.equal(i) != 1 {
        t.common.errorf("Consistency check on ProjLookupTable.SelectInto failed!  %x %x %x", tmp1, tmp2, tmp3)
    }
}

export function test_naf_lookup_table5(mutable t: &testing::T) {
    let mutable table = NafLookupTable5 {}
    table.from_p3(b)
    let mutable tmp1 = ProjCached {}
    let mutable tmp2 = ProjCached {}
    let mutable tmp3 = ProjCached {}
    let mutable tmp4 = ProjCached {}
    table.select_into(&tmp1, 9)
    table.select_into(&tmp2, 11)
    table.select_into(&tmp3, 7)
    table.select_into(&tmp4, 13)
    let mutable acc_p1x_p1 = ProjP1xP1 {}
    let mutable lhs = new_identity_point()
    let mutable rhs = new_identity_point()
    acc_p1x_p1.add(lhs, &tmp1)
    lhs.from_p1x_p1(&acc_p1x_p1)
    acc_p1x_p1.add(lhs, &tmp2)
    lhs.from_p1x_p1(&acc_p1x_p1)
    acc_p1x_p1.add(rhs, &tmp3)
    rhs.from_p1x_p1(&acc_p1x_p1)
    acc_p1x_p1.add(rhs, &tmp4)
    rhs.from_p1x_p1(&acc_p1x_p1)
    if lhs.equal(rhs) != 1 {
        t.common.errorf("Consistency check on nafLookupTable5 failed")
    }
}

export function test_naf_lookup_table8(mutable t: &testing::T) {
    let mutable table = NafLookupTable8 {}
    table.from_p3(b)
    let mutable tmp1 = AffineCached {}
    let mutable tmp2 = AffineCached {}
    let mutable tmp3 = AffineCached {}
    let mutable tmp4 = AffineCached {}
    table.select_into(&tmp1, 49)
    table.select_into(&tmp2, 11)
    table.select_into(&tmp3, 35)
    table.select_into(&tmp4, 25)
    let mutable acc_p1x_p1 = ProjP1xP1 {}
    let mutable lhs = new_identity_point()
    let mutable rhs = new_identity_point()
    acc_p1x_p1.add_affine(lhs, &tmp1)
    lhs.from_p1x_p1(&acc_p1x_p1)
    acc_p1x_p1.add_affine(lhs, &tmp2)
    lhs.from_p1x_p1(&acc_p1x_p1)
    acc_p1x_p1.add_affine(rhs, &tmp3)
    rhs.from_p1x_p1(&acc_p1x_p1)
    acc_p1x_p1.add_affine(rhs, &tmp4)
    rhs.from_p1x_p1(&acc_p1x_p1)
    if lhs.equal(rhs) != 1 {
        t.common.errorf("Consistency check on nafLookupTable8 failed")
    }
}
