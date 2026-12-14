// errorcheck
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 4458: gc accepts invalid method expressions
// like (**T).Method.

// X 0.0.1 — test/fixedbugs/issue4458.x
module main

export struct T {}

function (T).foo() {
}

function main() {
    let mutable av = T {}
    let mutable pav = &av
    (**t).foo(&pav)
}
