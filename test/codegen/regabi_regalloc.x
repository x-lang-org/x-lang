// asmcheck
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/regabi_regalloc.x
module codegen

//x:registerparams
function f1(a: integer, b: integer) {
    g(1, a, b)
}

//x:registerparams
function f2(a: integer, b: integer) {
    g(b, b, b)
}

//x:noinline
//x:registerparams
function g(_: integer, _: integer, _: integer) {
}
