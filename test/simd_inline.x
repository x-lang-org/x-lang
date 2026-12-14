// errorcheck -0 -m
//x:build goexperiment.simd && amd64
// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/simd_inline.x
module foo

import simd.archsimd

function has_closure(mutable a: archsimd::Int64x4, mutable b: archsimd::Int64x4, mutable c: archsimd::Int64x4, mutable d: archsimd::Int64x4) -> (archsimd::Int64x4, archsimd::Int64x4, archsimd::Int64x4, archsimd::Int64x4) {
    let mutable w = archsimd::Int64x4 {}
    let mutable x = archsimd::Int64x4 {}
    let mutable y = archsimd::Int64x4 {}
    let mutable z = archsimd::Int64x4 {}
    let shuf = function() {
        w = z.rotate_all_left(1).xor(a)
        x = w.rotate_all_left(3).xor(b)
        y = x.rotate_all_left(5).xor(c)
        z = y.rotate_all_left(7).xor(d)
        (a, b, c, d) = (b.rotate_all_left(1).xor(a.rotate_all_left(23)), c.rotate_all_left(1).xor(b.rotate_all_left(23)), d.rotate_all_left(1).xor(c.rotate_all_left(23)), a.rotate_all_left(1).xor(d.rotate_all_left(23)))
        w = z.rotate_all_left(1).xor(a)
        x = w.rotate_all_left(3).xor(b)
        y = x.rotate_all_left(5).xor(c)
        z = y.rotate_all_left(7).xor(d)
        (a, b, c, d) = (b.rotate_all_left(1).xor(a.rotate_all_left(23)), c.rotate_all_left(1).xor(b.rotate_all_left(23)), d.rotate_all_left(1).xor(c.rotate_all_left(23)), a.rotate_all_left(1).xor(d.rotate_all_left(23)))
        w = z.rotate_all_left(1).xor(a)
        x = w.rotate_all_left(3).xor(b)
        y = x.rotate_all_left(5).xor(c)
        z = y.rotate_all_left(7).xor(d)
        (a, b, c, d) = (b.rotate_all_left(1).xor(a.rotate_all_left(23)), c.rotate_all_left(1).xor(b.rotate_all_left(23)), d.rotate_all_left(1).xor(c.rotate_all_left(23)), a.rotate_all_left(1).xor(d.rotate_all_left(23)))
    }
    shuf()
    shuf()
    shuf()
    shuf()
    shuf()
    shuf()
    shuf()
    shuf()
    shuf()
    return (w, x, y, z)
}
