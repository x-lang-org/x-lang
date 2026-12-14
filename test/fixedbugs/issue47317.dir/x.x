// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 47317: ICE when calling ABI0 function via func value.

// X 0.0.1 — test/fixedbugs/issue47317.dir/x.x
module main

import unsafe as _

function main() {
    f()
}

export function f() -> any {
    let g_1 = g
    g_1(1)
    return g
}

//x:linkname g main.G
export extern function g(x: integer) -> [integer; 2]
