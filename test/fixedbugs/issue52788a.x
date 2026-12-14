// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 52788: miscompilation for boolean ops on ARM64.

// X 0.0.1 — test/fixedbugs/issue52788a.x
module main

import fmt
import reflect
import os

function f(next: () -> boolean) {
    {
        let mutable b = next()
        while b {
            fmt::printf("%v\n", b)
            os::exit(0)
            b = next()
        }
    }
}

function main() {
    let next = reflect::make_func(reflect::type_of(nil as () -> boolean), function(_: [reflect::Value]) -> [reflect::Value] {
        return [reflect::value_of(true)]
    })
    reflect::value_of(f).call([next])
}
