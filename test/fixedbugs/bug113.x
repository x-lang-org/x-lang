// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug113.x
module main

export interface I {}

function foo1(i: integer) -> integer {
    return i
}

function foo2(i: int32) -> int32 {
    return i
}

function main() {
    let mutable i: I = nil
    i = 1
    let v1 = assert_as<integer>(i)
    if foo1(v1) != 1 {
        panic(1)
    }
    let v2 = assert_as<integer>(i) as int32
    if foo2(v2) != 1 {
        panic(2)
    }
    should_panic(p1)
}

function p1() {
    let mutable i: I = nil
    i = 1
    let v3 = assert_as<int32>(i)
    if foo2(v3) != 1 {
        panic(3)
    }
}

function should_panic(f: () -> unit) {
    defer function() {
        if recover() == nil {
            panic("function should panic")
        }
    }()
    f()
}
