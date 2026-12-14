// errorcheck -0 -d=ssa/tighten/debug=1
//x:build arm64
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/tighten.x
module main

let mutable ga: integer

let mutable gb: integer

let mutable gc: integer

let mutable gd: integer

function move_values_with_memory_arg(len: integer) {
    {
        let mutable n = 0
        while n < len {
            let a = ga
            let b = gb
            let c = gc
            let d = gd
            if a == c {
                if b == d {
                    return
                }
            }
            n += 1
        }
    }
}
