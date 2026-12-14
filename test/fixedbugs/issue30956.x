// run
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Check for compile generated static data for literal
// composite struct

// X 0.0.1 — test/fixedbugs/issue30956.x
module main

import fmt

export struct X {
    export v: any,
    a: integer,
    b: integer,
    c: integer,
}

function pr(x: X) {
    fmt::println(x.v)
}

function main() {
    pr(X { v: struct { export a: integer } { a: 42 } })
}
