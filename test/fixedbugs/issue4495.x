// run
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue4495.x
module main

export interface I {
    private function m() -> integer
}

export struct T {}

function (T).m() -> integer {
    return 3
}

let mutable t: T

let ret = I::m(t)

function main() {
    if ret != 3 {
        println("ret = ", ret)
        panic("ret != 3")
    }
}
