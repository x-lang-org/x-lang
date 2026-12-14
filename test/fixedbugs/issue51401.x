// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 51401: bad inline info in generated interface method wrapper
// causes infinite loop in stack unwinding.

// X 0.0.1 — test/fixedbugs/issue51401.x
module main

import runtime

export interface Outer extends Inner {}

struct Impl {}

export function new() -> Outer {
    return &Impl {}
}

export interface Inner {
    function do_stuff() -> Error
}

export function (a: &Impl).do_stuff() -> Error {
    return new_error()
}

function new_error() -> Error {
    let stack = ([uintptr])::with_length(50)
    runtime::callers(2, stack[..])
    return nil
}

function main() {
    let funcs = list_funcs(new())
    for f in funcs {
        f()
    }
}

function list_funcs(outer: Outer) -> [() -> Error] {
    return [outer.do_stuff]
}
