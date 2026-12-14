// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/elliptic/p256_test.go
module elliptic

import math.big
import testing

struct ScalarMultTest {
    k: string,
    x_in: string,
    y_in: string,
    x_out: string,
    y_out: string,
}

let p256_mult_tests: [ScalarMultTest] = [ScalarMultTest {
    k: "2a265f8bcbdcaf94d58519141e578124cb40d64a501fba9c11847b28965bc737",
    x_in: "023819813ac969847059028ea88a1f30dfbcde03fc791d3a252c6b41211882ea",
    y_in: "f93e4ae433cc12cf2a43fc0ef26400c0e125508224cdb649380f25479148a4ad",
    x_out: "4d4de80f1534850d261075997e3049321a0864082d24a917863366c0724f5ae3",
    y_out: "a22d2b7f7818a3563e0f7a76c9bf0921ac55e06e2e4d11795b233824b1db8cc0",
}, ScalarMultTest {
    k: "313f72ff9fe811bf573176231b286a3bdb6f1b14e05c40146590727a71c3bccd",
    x_in: "cc11887b2d66cbae8f4d306627192522932146b42f01d3c6f92bd5c8ba739b06",
    y_in: "a2f08a029cd06b46183085bae9248b0ed15b70280c7ef13a457f5af382426031",
    x_out: "831c3f6b5f762d2f461901577af41354ac5f228c2591f84f8a6e51e2e3f17991",
    y_out: "93f90934cd0ef2c698cc471c60a93524e87ab31ca2412252337f364513e43684",
}]

export function test_p256_base_mult(mutable t: &testing::T) {
    let p256 = p256()
    let mutable p256_generic = generic_params_for_curve(p256)
    let mutable scalars = ([&big::Int])::with_capacity(p224_base_mult_tests.length() + 1)
    for e in p224_base_mult_tests {
        let (k, _) = (&big::Int {}).set_string(e.k, 10)
        scalars = scalars.appending(k)
    }
    let mutable k = (&big::Int {}).set_int64(1)
    k.lsh(k, 500)
    scalars = scalars.appending(k)
    for (i, k) in scalars {
        let (mutable x, mutable y) = p256.scalar_base_mult(k.bytes())
        let (x2, y2) = p256_generic.scalar_base_mult(k.bytes())
        if x.cmp(x2) != 0 or y.cmp(y2) != 0 {
            t.common.errorf("#%d: got (%x, %x), want (%x, %x)", i, x, y, x2, y2)
        }
        if testing::short() and i > 5 {
            break
        }
    }
}

export function test_p256_mult(mutable t: &testing::T) {
    let p256 = p256()
    for (i, e) in p256_mult_tests {
        let (x, _) = (&big::Int {}).set_string(e.x_in, 16)
        let (y, _) = (&big::Int {}).set_string(e.y_in, 16)
        let (mutable k, _) = (&big::Int {}).set_string(e.k, 16)
        let (expected_x, _) = (&big::Int {}).set_string(e.x_out, 16)
        let (expected_y, _) = (&big::Int {}).set_string(e.y_out, 16)
        let (mutable xx, mutable yy) = p256.scalar_mult(x, y, k.bytes())
        if xx.cmp(expected_x) != 0 or yy.cmp(expected_y) != 0 {
            t.common.errorf("#%d: got (%x, %x), want (%x, %x)", i, xx, yy, expected_x, expected_y)
        }
    }
}

export function test_issue52075(mutable t: &testing::T) {
    let gx = p256().params().gx
    let gy = p256().params().gy
    let mutable scalar = ([byte])::with_length(33)
    scalar[32] = 1
    let (mutable x, mutable y) = p256().scalar_base_mult(scalar)
    if x.cmp(gx) != 0 or y.cmp(gy) != 0 {
        t.common.errorf("unexpected output (%v,%v)", x, y)
    }
    (x, y) = p256().scalar_mult(gx, gy, scalar)
    if x.cmp(gx) != 0 or y.cmp(gy) != 0 {
        t.common.errorf("unexpected output (%v,%v)", x, y)
    }
}
