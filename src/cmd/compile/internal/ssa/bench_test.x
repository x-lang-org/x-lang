// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/bench_test.go
module ssa

import math.rand
import testing
import unsafe as _

let mutable d: integer

//go:noinline
function fn(a: integer, b: integer) -> boolean {
    let mutable c = false
    if a > 0 {
        if b < 0 {
            d = d + 1
        }
        c = true
    }
    return c
}

//go:linkname benchmark_phiopt_pass cmd/compile/internal/ssa.BenchmarkPhioptPass
export function benchmark_phiopt_pass(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            let a = rand::perm(i / 10 + 10)
            {
                let mutable i = 1
                while i < a.length() / 2 {
                    fn(a[i] - a[i - 1], a[i + a.length() / 2 - 2] - a[i + a.length() / 2 - 1])
                    i += 1
                }
            }
            i += 1
        }
    }
}

export struct Point {
    export x: integer,
    export y: integer,
}

//go:noinline
function sign(p1: Point, p2: Point, p3: Point) -> boolean {
    return (p1.x - p3.x) * (p2.y - p3.y) - (p2.x - p3.x) * (p1.y - p3.y) < 0
}

//go:linkname benchmark_invert_less_than_noov cmd/compile/internal/ssa.BenchmarkInvertLessThanNoov
export function benchmark_invert_less_than_noov(b: &testing::B) {
    let p1 = Point { x: 1, y: 2 }
    let p2 = Point { x: 2, y: 3 }
    let p3 = Point { x: 3, y: 4 }
    {
        let mutable i = 0
        while i < b.n {
            sign(p1, p2, p3)
            i += 1
        }
    }
}
