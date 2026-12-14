// asmcheck -gcflags=-clobberdeadreg
//x:build amd64
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/clobberdeadreg.x
module codegen

export struct S {
    a: integer,
    b: integer,
    c: integer,
    d: integer,
    e: integer,
    f: integer,
}

export function f(a: integer, b: integer, c: integer, d: S) {
    stack_args_call(([integer; 10]) { a, b, c })
    reg_args_call(a, b, c, d)
}

//x:noinline
export function stack_args_call(_: [integer; 10]) {
}

//x:noinline
//x:registerparams
export function reg_args_call(_: integer, _: integer, _: integer, _: S) {
}
