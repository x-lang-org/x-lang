// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue47684b.x
module main

function f<G>() -> any {
    return function() -> any {
        return function() -> any {
            let x: G = G::zero()
            return x
        }()
    }()
}

function main() {
    let x = f<integer>()
    {
        let (v, ok) = try_as<integer>(x)
        if not ok or v != 0 {
            panic("bad")
        }
    }
}
