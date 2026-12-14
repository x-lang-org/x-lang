// run
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 18994: SSA didn't handle DOT STRUCTLIT for zero-valued
// STRUCTLIT.

// X 0.0.1 — test/fixedbugs/issue18994.x
module main

// large struct - not SSA-able
export struct T {
    a: integer,
    b: integer,
    c: integer,
    d: integer,
    e: integer,
    f: integer,
    g: integer,
    h: integer,
}

function main() {
    let x = T {}.a
    if x != 0 {
        panic("FAIL")
    }
}
