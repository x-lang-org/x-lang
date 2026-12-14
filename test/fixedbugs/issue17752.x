// run
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue17752.x
module main

function f(m: {string: integer}) -> integer {
    return m["a"]
}

function g(m: {[string; 8]: integer}) -> integer {
    return m[([string; 8]) { "a", "a", "a", "a", "a", "a", "a", "a" }]
}

function main() {
    let m = ({[string; 8]: integer})::new()
    g(m)
}
