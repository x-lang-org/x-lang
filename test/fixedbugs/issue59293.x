// run
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue59293.x
module main

import unsafe

//x:noinline
function f(x: [byte]) -> boolean {
    return unsafe::slice_data(x) != nil
}

//x:noinline
function g(x: string) -> boolean {
    return unsafe::string_data(x) != nil
}

function main() {
    if f(nil) {
        panic("bad f")
    }
    if g("") {
        panic("bad g")
    }
}
