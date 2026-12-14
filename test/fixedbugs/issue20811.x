// run
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 20811: slice-in-bound check is lowered incorrectly on
// amd64p32.

// X 0.0.1 — test/fixedbugs/issue20811.x
module main

function main() {
    let i = g()
    _ = "x"[i as int32]
    let j = g()
    _ = "x"[..<j as int32]
}

//x:noinline
function g() -> int64 {
    return 4398046511104
}
