// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements a GCD benchmark.
// Usage: go test math/big -test.bench GCD

// Translated from go1.27.5 src/math/big/gcd_test.go
module big

import math.rand
import testing

// rand_int returns a pseudo-random Int in the range [1<<(size-1), (1<<size) - 1]
function rand_int(r: &rand::Rand, size: uint) -> &Int {
    let n = (&Int {}).lsh(int_one, size - 1)
    let mutable x = (&Int {}).rand(r, n)
    return x.add(x, n)
}

function run_gcd(mutable b: &testing::B, a_size: uint, b_size: uint) {
    if is_race_builder and (a_size > 1000 or b_size > 1000) {
        b.common.skip("skipping on race builder")
    }
    b.run("WithoutXY", function(b: &testing::B) {
        run_gcd_ext(b, a_size, b_size, false)
    })
    b.run("WithXY", function(b: &testing::B) {
        run_gcd_ext(b, a_size, b_size, true)
    })
}

function run_gcd_ext(mutable b: &testing::B, a_size: uint, b_size: uint, calc_xy: boolean) {
    b.stop_timer()
    let r = rand::new(rand::new_source(1234))
    let aa = rand_int(r, a_size)
    let bb = rand_int(r, b_size)
    let mutable x: &Int = nil
    let mutable y: &Int = nil
    if calc_xy {
        x = &Int {}
        y = &Int {}
    }
    b.start_timer()
    {
        let mutable i = 0
        while i < b.n {
            (&Int {}).gcd(x, y, aa, bb)
            i += 1
        }
    }
}

export function benchmark_gcd10x10(b: &testing::B) {
    run_gcd(b, 10, 10)
}

export function benchmark_gcd10x100(b: &testing::B) {
    run_gcd(b, 10, 100)
}

export function benchmark_gcd10x1000(b: &testing::B) {
    run_gcd(b, 10, 1000)
}

export function benchmark_gcd10x10000(b: &testing::B) {
    run_gcd(b, 10, 10000)
}

export function benchmark_gcd10x100000(b: &testing::B) {
    run_gcd(b, 10, 100000)
}

export function benchmark_gcd100x100(b: &testing::B) {
    run_gcd(b, 100, 100)
}

export function benchmark_gcd100x1000(b: &testing::B) {
    run_gcd(b, 100, 1000)
}

export function benchmark_gcd100x10000(b: &testing::B) {
    run_gcd(b, 100, 10000)
}

export function benchmark_gcd100x100000(b: &testing::B) {
    run_gcd(b, 100, 100000)
}

export function benchmark_gcd1000x1000(b: &testing::B) {
    run_gcd(b, 1000, 1000)
}

export function benchmark_gcd1000x10000(b: &testing::B) {
    run_gcd(b, 1000, 10000)
}

export function benchmark_gcd1000x100000(b: &testing::B) {
    run_gcd(b, 1000, 100000)
}

export function benchmark_gcd10000x10000(b: &testing::B) {
    run_gcd(b, 10000, 10000)
}

export function benchmark_gcd10000x100000(b: &testing::B) {
    run_gcd(b, 10000, 100000)
}

export function benchmark_gcd100000x100000(b: &testing::B) {
    run_gcd(b, 100000, 100000)
}
