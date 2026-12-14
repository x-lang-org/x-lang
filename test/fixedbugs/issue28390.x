// run
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 28390/28430: Function call arguments were not
// converted correctly under some circumstances.

// X 0.0.1 — test/fixedbugs/issue28390.x
module main

import fmt

export struct A {
    export k: integer,
    export s: string,
    export m: {string: string},
}

function new_a(k: integer, s: string) -> A {
    let mutable a = A {}
    a.k = k
    a.s = s
    a.m = ({string: string})::new()
    a.m[s] = s
    return a
}

function proxy() -> (integer, A) {
    return (1, new_a(2, "3"))
}

function consume(x: integer, a: any) {
    fmt::println(x)
    fmt::println(a)
}

function main() {
    consume(proxy())
}
