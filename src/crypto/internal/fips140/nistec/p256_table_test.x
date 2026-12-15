// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build (!amd64 && !arm64 && !ppc64le && !s390x) || purego

// X 0.0.3 — src/crypto/internal/fips140/nistec/p256_table_test.x
module nistec

import bytes
import crypto.internal.fips140.nistec.fiat
import fmt
import testing
import unsafe as _

//x:linkname test_p256_precomputed_table crypto/internal/fips140/nistec.TestP256PrecomputedTable
export function test_p256_precomputed_table(mutable t: &testing::T) {
    let base = new_p256_point().set_generator()
    {
        let mutable i_iter_0 = 0
        while i_iter_0 < 43 {
            let mutable i = i_iter_0
            t.run(fmt::sprintf("table[%d]", i), function(t: &testing::T) {
                test_p256_affine_table(t, base, &p256_generator_tables[i])
            })
            {
                let mutable k = 0
                while k < 6 {
                    base.double(base)
                    k += 1
                }
            }
            i_iter_0 += 1
        }
    }
}

//x:linkname test_p256_affine_table crypto/internal/fips140/nistec.testP256AffineTable
function test_p256_affine_table(mutable t: &testing::T, base: &P256Point, table: &P256AffineTable) {
    let mutable p = new_p256_point()
    let mutable z_inv = &fiat::P256Element {}
    {
        let mutable j = 0
        while j < 32 {
            p.add(p, base)
            z_inv.invert(&p.z)
            p.x.mul(&p.x, z_inv)
            p.y.mul(&p.y, z_inv)
            p.z.one()
            if not bytes::equal(table[j].x.bytes(), p.x.bytes()) or not bytes::equal(table[j].y.bytes(), p.y.bytes()) {
                t.fatalf("incorrect table entry at index %d", j)
            }
            j += 1
        }
    }
}
