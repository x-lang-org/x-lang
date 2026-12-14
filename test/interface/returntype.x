// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test interface methods with different return types are distinct.

// X 0.0.1 — test/interface/returntype.x
module main

export struct S {
    a: integer,
}

export struct T {
    b: string,
}

export function (s: &S).name() -> int8 {
    return 1
}

export function (t: &T).name() -> int64 {
    return 64
}

export interface I1 {
    function name() -> int8
}

export interface I2 {
    function name() -> int64
}

function main() {
    should_panic(p1)
}

function p1() {
    let mutable i1: I1 = nil
    let s: &S = nil
    i1 = s
    print((assert_as<I2>(i1)).name())
}

function should_panic(f: () -> unit) {
    defer function() {
        if recover() == nil {
            panic("function should panic")
        }
    }()
    f()
}
