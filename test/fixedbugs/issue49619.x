// build
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This testcase caused a linker crash in DWARF generation.

// X 0.0.1 — test/fixedbugs/issue49619.x
module main

//x:noinline
function f() -> any {
    let a: [any] = nil
    return a[0]
}

function main() {
    f()
}
