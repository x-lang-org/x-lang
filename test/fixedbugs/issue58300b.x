// run
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue58300b.x
module main

import reflect
import runtime

export struct T {
    a: integer,
    b: integer,
}

function f(t: &T) -> integer {
    if t != nil {
        return t.b
    }
    return 0
}

function g(t: &T) -> integer {
    return f(t) + 5
}

function main() {
    x(f)
    x(g)
}

function x(v: any) {
    println(runtime::func_for_pc(reflect::value_of(v).pointer()).name())
}
