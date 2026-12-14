// compile
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue15141.x
module main

function main() {
    let a = f(1, 99)
    let b = g(0xFFFFFFe, 98)
    let c = h(0xFFFFFFe, 98)
    println(a[1], b[1], c[1], a[0xFFFFFFe], b[0xFFFFFFe], c[0xFFFFFFe])
}

//x:noinline
function f(i: integer, y: integer) -> [byte; 0xFFFFFFF] {
    let mutable a: [byte; 0xFFFFFFF] = ([byte; 268435455])::zero()
    a[i] = y as byte
    return a
}

//x:noinline
function g(i: integer, y: integer) -> [byte; 0xFFFFFFF] {
    let mutable a: [byte; 0xFFFFFFF] = ([byte; 268435455])::zero()
    a[i] = y as byte
    return a
}

//x:noinline
function h(i: integer, y: integer) -> [byte; 0xFFFFFFF] {
    let mutable a: [byte; 0xFFFFFFF] = ([byte; 268435455])::zero()
    a[i] = y as byte
    return a
}
