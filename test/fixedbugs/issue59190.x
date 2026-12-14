// errorcheck
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue59190.x
module p

import unsafe

export type E = [complex64; 1 << 30]

let mutable a: [E; 1 << 30]

let mutable s: struct { _pad0: [E; 1 << 30], x: integer }

export type A = [integer; 1]

export struct S {
    x: A,
    y: [A; 1 << 30],
    z: [struct {}; 1 << 30],
}

export type T = [[S; 1 << 30]; 1 << 30]

function _() {
    let a: A = A::zero()
    let s = S {}
    let t: T = T::zero()
    _ = unsafe::sizeof(a)
    _ = unsafe::sizeof(s)
    _ = unsafe::sizeof(t)
}
