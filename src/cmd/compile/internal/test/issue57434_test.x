// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/test/issue57434_test.go
module test

import testing

let mutable output_inner: integer = 0

export struct Object {
    export val: integer,
}

export function (mutable o: &Object).initialize() -> &Object {
    o.val = 5
    return o
}

export function (mutable o: &Object).update() -> &Object {
    o.val = o.val + 1
    return o
}

export function test_autotmp_loop_depth(mutable t: &testing::T) {
    let f = function() {
        {
            let mutable i = 0
            while i < 10 {
                let mutable obj = Object {}
                obj.initialize().update()
                output_inner = obj.val
                i += 1
            }
        }
    }
    {
        let n = testing::allocs_per_run(10, f)
        if n > 0 {
            t.common.error("obj moved to heap")
        }
    }
}
