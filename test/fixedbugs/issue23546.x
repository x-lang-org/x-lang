// run
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 23546: type..eq function not generated when
// DWARF is disabled.

// X 0.0.1 — test/fixedbugs/issue23546.x
module main

function main() {
    use(f() == f())
}

function f() -> [any; 2] {
    let out: [any; 2] = ([any; 2])::zero()
    return out
}

//x:noinline
function use(_: boolean) {
}
