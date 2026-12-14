// run
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 27961: some optimizations generate OffPtr with wrong
// types, which causes invalid bytecode on Wasm.

// X 0.0.1 — test/fixedbugs/issue27961.x
module main

import math

export type Vec2 = [float; 2]

function main() {
    let a: Vec2 = Vec2::zero()
    a.a().b().c().d()
}

export function (v: Vec2).a() -> Vec2 {
    return Vec2 { v[0], v[0] }
}

export function (v: Vec2).b() -> Vec2 {
    return Vec2 { 1.0 / v.d(), 0 }
}

export function (v: Vec2).c() -> Vec2 {
    return Vec2 { v[0], v[0] }
}

export function (v: Vec2).d() -> float {
    return math::sqrt(v[0])
}
