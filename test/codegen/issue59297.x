// asmcheck
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/issue59297.x
module codegen

function f(x: integer, y: integer, mutable p: &integer) {
    h(8, x)
    *p = y
}

//x:noinline
function h(a: integer, b: integer) {
}
