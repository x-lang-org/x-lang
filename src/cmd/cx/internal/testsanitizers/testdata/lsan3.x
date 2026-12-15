// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import "C" as c

export struct S {
    p: &C::Int,
}

let mutable p: &S

//x:noinline
export function f() {
    p = &S { p: C::test() }
}

function clear_stack(mutable n: integer) {
    if n > 0 {
        clear_stack(n - 1)
    }
}

function main() {
    f()
    clear_stack(100)
    C::clear_stack(100)
}
