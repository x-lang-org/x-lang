// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/nistec/benchmark_test.go
module nistec_test

import crypto.internal.fips140.nistec
import crypto.rand
import testing
import unsafe as _

interface NistPoint<T> {
    function bytes() -> [byte]
    function set_generator() -> T
    function set_bytes(_: [byte]) -> (T, Error)
    function add(_: T, _: T) -> T
    function double(_: T) -> T
    function scalar_mult(_: T, _: [byte]) -> (T, Error)
    function scalar_base_mult(_: [byte]) -> (T, Error)
}

//go:linkname benchmark_scalar_mult crypto/internal/fips140/nistec.BenchmarkScalarMult
export function benchmark_scalar_mult(mutable b: &testing::B) {
    b.run("P224", function(b: &testing::B) {
        benchmark_scalar_mult_inner(b, nistec::new_p224_point().set_generator(), 28)
    })
    b.run("P256", function(b: &testing::B) {
        benchmark_scalar_mult_inner(b, nistec::new_p256_point().set_generator(), 32)
    })
    b.run("P384", function(b: &testing::B) {
        benchmark_scalar_mult_inner(b, nistec::new_p384_point().set_generator(), 48)
    })
    b.run("P521", function(b: &testing::B) {
        benchmark_scalar_mult_inner(b, nistec::new_p521_point().set_generator(), 66)
    })
}

function benchmark_scalar_mult_inner<P: NistPoint<P>>(mutable b: &testing::B, p: P, scalar_size: integer) {
    let scalar = ([byte])::with_length(scalar_size)
    rand::read(scalar)
    b.report_allocs()
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            p.scalar_mult(p, scalar)
            i += 1
        }
    }
}

//go:linkname benchmark_scalar_base_mult crypto/internal/fips140/nistec.BenchmarkScalarBaseMult
export function benchmark_scalar_base_mult(mutable b: &testing::B) {
    b.run("P224", function(b: &testing::B) {
        benchmark_scalar_base_mult_inner(b, nistec::new_p224_point().set_generator(), 28)
    })
    b.run("P256", function(b: &testing::B) {
        benchmark_scalar_base_mult_inner(b, nistec::new_p256_point().set_generator(), 32)
    })
    b.run("P384", function(b: &testing::B) {
        benchmark_scalar_base_mult_inner(b, nistec::new_p384_point().set_generator(), 48)
    })
    b.run("P521", function(b: &testing::B) {
        benchmark_scalar_base_mult_inner(b, nistec::new_p521_point().set_generator(), 66)
    })
}

function benchmark_scalar_base_mult_inner<P: NistPoint<P>>(mutable b: &testing::B, p: P, scalar_size: integer) {
    let scalar = ([byte])::with_length(scalar_size)
    rand::read(scalar)
    b.report_allocs()
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            p.scalar_base_mult(scalar)
            i += 1
        }
    }
}
