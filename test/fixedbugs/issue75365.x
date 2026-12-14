// run
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue75365.x
module main

import fmt
import unsafe

export struct S {
    p: &byte,
    a: string,
    b: string,
    c: int64,
    d: int64,
}

function main() {
    let mutable s = &S { p: nil, a: "foo", b: "foo", c: 0, d: 0 }
    s.a = ""
    s.b = "bar"
    s.c = 33
    let z = (&s.a) as unsafe::Pointer as &[uintptr; 2]
    fmt::printf("%x %x\n", z[0], z[1])
}
