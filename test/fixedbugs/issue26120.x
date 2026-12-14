// compile
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 26120: INDEX of 1-element but non-SSAable array
// is mishandled when building SSA.

// X 0.0.1 — test/fixedbugs/issue26120.x
module p

export type T = [struct { f: [integer], i: integer, j: integer }; 1]

export function f() {
    let v: T = T::zero()
    let f = function() -> T {
        return v
    }
    _ = (nil as [integer])[f()[0].i]
}
