// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 52953: miscompilation for composite literal assignment
// when LHS is address-taken.

// X 0.0.1 — test/fixedbugs/issue52953.x
module main

export struct T {
    export field1: boolean,
}

function main() {
    let mutable ret = T {}
    ret.field1 = true
    let v: &boolean = &ret.field1
    ret = T { field1: *v }
    check(ret.field1)
}

//x:noinline
function check(b: boolean) {
    if not b {
        panic("FAIL")
    }
}
