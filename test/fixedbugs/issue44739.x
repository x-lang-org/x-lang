// compile
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// issue 44739: cmd/compile: incorrect offset in MOVD
// load/store on ppc64/ppc64le causes assembler error.
// Test other 8 byte loads and stores where the
// compile time offset is not aligned to 8, as
// well as cases where the offset is not known
// until link time (e.g. gostrings).

// X 0.0.1 — test/fixedbugs/issue44739.x
module main

import fmt

export struct T {
    x: [byte; 4],
    y: [byte; 8],
}

let mutable st: T

const GOSTRING1 = "abc"

const GOSTRING2 = "defghijk"

const GOSTRING3 = "lmnopqrs"

function f(a: T, _: byte, b: T) -> boolean {
    return a.y == b.y
}

function g(a: T) {
    a.y[..].copy_from(GOSTRING2)
}

function main() {
    let t1 = T {}
    let t2 = T {}
    st.y[..].copy_from(GOSTRING2)
    t1.y[..].copy_from(st.y[..])
    t2.y[..].copy_from(GOSTRING3)
    if not f(t1, 'a', t2) {
        fmt::printf("FAIL: %s\n", GOSTRING1)
    }
}
