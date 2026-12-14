// compile
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue7547.x
module main

function f() -> {string: any} {
    let p: &{string: {string: any}} = nil
    _ = p
    return nil
}

function main() {
    f()
}
