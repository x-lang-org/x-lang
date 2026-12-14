// errorcheck -0 -d=nil
//x:build !wasm && !aix
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that nil checks are removed.
// Optimization is enabled.

// X 0.0.1 — test/nilptr5.x
module p

function f5(p: &float32, q: &float, mutable r: &float32, mutable s: &float) -> float {
    let x = (*p) as float
    let y = *q
    *r = 7
    *s = 9
    return x + y
}

export struct T {
    b: [byte; 29],
}

function f6(p: &T, mutable q: &T) {
    let x = *p
    *q = x
}

// make sure to remove nil check for memory move (issue #18003)
function f8(t: &struct { b: [integer; 8] }) -> struct { b: [integer; 8] } {
    return *t
}

// nil check is removed for pointer write (which involves a
// write barrier).
function f9(mutable x: &&integer, y: &integer) {
    *x = y
}
