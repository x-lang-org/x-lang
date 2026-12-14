// run
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 26153. The write to ps was incorrectly
// removed by the dead auto elimination pass.

// X 0.0.1 — test/fixedbugs/issue26153.x
module main

const HELLO = "hello world"

function main() {
    let mutable s: string = ""
    mangle(&s)
    if s != HELLO {
        panic("write incorrectly elided")
    }
}

//x:noinline
function mangle(mutable ps: &string) {
    if ps == nil {
        let mutable s: string = ""
        ps = &s
    }
    *ps = HELLO
}
