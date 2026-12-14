// run
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Multiple inlined calls to a function that causes
// redundant address loads.

// X 0.0.1 — test/fixedbugs/bug409.x
module main

export function f(v: [float; 2]) -> [float; 2] {
    return ([float; 2]) { v[0], v[1] }
}

function main() {
    let a = f(([float; 2]) { 1, 2 })
    let b = f(([float; 2]) { 3, 4 })
    println(a[0], a[1], b[0], b[1])
}
