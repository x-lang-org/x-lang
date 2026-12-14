// asmcheck
// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/issue66585.x
module codegen

let x = function() -> integer {
    let mutable n = 0
    f(&n)
    return n
}()

function f(mutable p: &integer) {
    *p = 1
}

let y = 1

// z can be static initialized.
// amd64:-"MOVQ"
let z = y
