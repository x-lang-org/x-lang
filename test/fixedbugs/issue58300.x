// run
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue58300.x
module main

import reflect
import runtime

function f(n: integer) -> integer {
    return n % 2
}

function g(n: integer) -> integer {
    return f(n)
}

function name(fn: any) -> string {
    return runtime::func_for_pc(reflect::value_of(fn).pointer() as uintptr).name()
}

function main() {
    println(name(f))
    println(name(g))
}
