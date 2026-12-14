// run
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue15992.x
module main

import fmt

function f(a: [byte]) -> ([byte], [byte]) {
    return (a, "abc" as [byte])
}

function g(a: [byte]) -> ([byte], string) {
    return (a, "abc")
}

function h(m: {integer: integer}) -> ({integer: integer}, integer) {
    return (m, 0)
}

function main() {
    let a: [byte] = [1, 2, 3]
    let mutable n = copy(f(a))
    fmt::println(n, a)
    let b: [byte] = [1, 2, 3]
    n = copy(g(b))
    fmt::println(n, b)
    let m = { 0: 0 }
    fmt::println(m.length())
    delete(h(m))
    fmt::println(m.length())
}
