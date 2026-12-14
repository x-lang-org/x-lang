// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/nistec/fiat/benchmark_test.go
module fiat_test

import crypto.internal.fips140.nistec.fiat
import testing

export function benchmark_mul(mutable b: &testing::B) {
    b.run("P224", function(mutable b: &testing::B) {
        let mutable v = (&fiat::P224Element {}).one()
        b.report_allocs()
        b.reset_timer()
        {
            let mutable i = 0
            while i < b.n {
                v.mul(v, v)
                i += 1
            }
        }
    })
    b.run("P384", function(mutable b: &testing::B) {
        let mutable v = (&fiat::P384Element {}).one()
        b.report_allocs()
        b.reset_timer()
        {
            let mutable i = 0
            while i < b.n {
                v.mul(v, v)
                i += 1
            }
        }
    })
    b.run("P521", function(mutable b: &testing::B) {
        let mutable v = (&fiat::P521Element {}).one()
        b.report_allocs()
        b.reset_timer()
        {
            let mutable i = 0
            while i < b.n {
                v.mul(v, v)
                i += 1
            }
        }
    })
}

export function benchmark_square(mutable b: &testing::B) {
    b.run("P224", function(mutable b: &testing::B) {
        let mutable v = (&fiat::P224Element {}).one()
        b.report_allocs()
        b.reset_timer()
        {
            let mutable i = 0
            while i < b.n {
                v.square(v)
                i += 1
            }
        }
    })
    b.run("P384", function(mutable b: &testing::B) {
        let mutable v = (&fiat::P384Element {}).one()
        b.report_allocs()
        b.reset_timer()
        {
            let mutable i = 0
            while i < b.n {
                v.square(v)
                i += 1
            }
        }
    })
    b.run("P521", function(mutable b: &testing::B) {
        let mutable v = (&fiat::P521Element {}).one()
        b.report_allocs()
        b.reset_timer()
        {
            let mutable i = 0
            while i < b.n {
                v.square(v)
                i += 1
            }
        }
    })
}
