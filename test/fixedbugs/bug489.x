// compile
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// The gccgo compiler had a bug: mentioning a function type in an
// expression in a function literal messed up the list of variables
// referenced in enclosing functions.

// X 0.0.1 — test/fixedbugs/bug489.x
module main

function main() {
    let v1 = 0
    let v2 = 0
    let f = function() {
        let a = v1
        let g = nil as () -> unit
        let b = v2
        (_, _, _) = (a, g, b)
    }
    (_, _, _) = (v1, v2, f)
}
