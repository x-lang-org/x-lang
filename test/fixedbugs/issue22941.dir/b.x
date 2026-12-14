// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue22941.dir/b.x
module p

import "./a" as q

export struct T {
    export x: &q::P,
}

export function f(mutable in: &T, mutable out: &T) {
    *out = *in
    if in.x != nil {
        let in = &in.x
        let mutable out = &out.x
        if *in == nil {
            *out = nil
        } else {
            *out = &q::P::zero()
            **out = **in
        }
    }
    return
}

//x:noinline
export function g(x: &T, y: &T) {
    f(x, y)
}
