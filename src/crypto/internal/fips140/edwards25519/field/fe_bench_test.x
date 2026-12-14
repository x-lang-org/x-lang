// Copyright (c) 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/edwards25519/field/fe_bench_test.go
module field

import testing
import unsafe as _

//go:linkname benchmark_add crypto/internal/fips140/edwards25519/field.BenchmarkAdd
export function benchmark_add(mutable b: &testing::B) {
    let mutable x = (&Element {}).one()
    let y = (&Element {}).add(x, x)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            x.add(x, y)
            i += 1
        }
    }
}

//go:linkname benchmark_multiply crypto/internal/fips140/edwards25519/field.BenchmarkMultiply
export function benchmark_multiply(mutable b: &testing::B) {
    let mutable x = (&Element {}).one()
    let y = (&Element {}).add(x, x)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            x.multiply(x, y)
            i += 1
        }
    }
}

//go:linkname benchmark_square crypto/internal/fips140/edwards25519/field.BenchmarkSquare
export function benchmark_square(mutable b: &testing::B) {
    let mutable x = (&Element {}).add(fe_one, fe_one)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            x.square(x)
            i += 1
        }
    }
}

//go:linkname benchmark_invert crypto/internal/fips140/edwards25519/field.BenchmarkInvert
export function benchmark_invert(mutable b: &testing::B) {
    let mutable x = (&Element {}).add(fe_one, fe_one)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            x.invert(x)
            i += 1
        }
    }
}

//go:linkname benchmark_mult32 crypto/internal/fips140/edwards25519/field.BenchmarkMult32
export function benchmark_mult32(mutable b: &testing::B) {
    let mutable x = (&Element {}).one()
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            x.mult32(x, 0xaa42aa42)
            i += 1
        }
    }
}

//go:linkname benchmark_bytes crypto/internal/fips140/edwards25519/field.BenchmarkBytes
export function benchmark_bytes(mutable b: &testing::B) {
    let mutable x = (&Element {}).one()
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            x.bytes()
            i += 1
        }
    }
}
