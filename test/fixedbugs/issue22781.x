// run
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue22781.x
module main

import runtime.debug

export struct T {
    a: integer,
    b: integer,
}

function main() {
    debug::set_gc_percent(1)
    {
        let mutable i = 0
        while i < 100000 {
            let mutable m = ({&T: struct {}})::with_capacity(0)
            {
                let mutable j = 0
                while j < 20 {
                    let k = &T {}
                    m[k] = struct {}
                    j += 1
                }
            }
            i += 1
        }
    }
}
