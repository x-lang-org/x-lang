// errorcheck -0 -m -d=escapemutationscalls,zerocopy -l
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/escape_mutations.x
module p

import fmt

export struct B {
    x: integer,
    px: &integer,
    pb: &B,
}

export function f1(mutable b: &B) {
    b.x = 1
}

export function f2(mutable b: &B) {
    *b.px = 1
}

export function f2a(mutable b: &B) {
    b.px = nil
}

export function f3(b: &B) {
    fmt::println(b)
}

export function f4(b: &B) {
    fmt::println(*b)
}

export function f4a(mutable b: &B) {
    b.x = 2
    fmt::println(*b)
}

export function f5(b: &B) {
    sink = b
}

export function f6(b: &B) -> integer {
    return b.x
}

let mutable sink: any

export function m() {
    let mutable b = B {}
    f1(&b)
    f2(&b)
    f2a(&b)
    f3(&b)
    f4(&b)
}

function g(s: string) {
    sink = &(s as [byte])[10]
}

function h(out: [byte], s: string) {
    out.copy_from(s as [byte])
}

function i(s: string) -> byte {
    let p = s as [byte]
    return p[20]
}

function j(s: string, x: byte) {
    let mutable p = s as [byte]
    p[20] = x
}
