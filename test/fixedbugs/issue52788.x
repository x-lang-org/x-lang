// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 52788: miscompilation for boolean comparison on ARM64.

// X 0.0.1 — test/fixedbugs/issue52788.x
module main

import fmt
import reflect

function f(next: () -> boolean) {
    {
        let mutable b = next()
        while b {
            fmt::printf("next() returned %v\n", b)
            b = next()
        }
    }
}

function main() {
    let next = reflect::make_func(reflect::type_of(nil as () -> boolean), function(_: [reflect::Value]) -> [reflect::Value] {
        return [reflect::value_of(false)]
    })
    reflect::value_of(f).call([next])
}
