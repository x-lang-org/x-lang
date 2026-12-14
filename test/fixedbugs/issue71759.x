// run
// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue71759.x
module main

//x:noinline
function f(p: &[int32; 2]) -> (int64, int64) {
    return (p[0] as int64, p[1] as int64)
}

function main() {
    let mutable p = ([int32; 2]) { -1, -1 }
    let (x, y) = f(&p)
    if x != -1 or y != -1 {
        println(x, y)
    }
}
