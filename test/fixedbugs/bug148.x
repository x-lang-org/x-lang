// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug148.x
module main

export struct T {
    a: integer,
    b: integer,
}

function println(x: integer, y: integer) {
}

function f(x: any) -> any {
    struct T {
        a: integer,
        b: integer,
    }
    if x == nil {
        return T { a: 2, b: 3 }
    }
    let t = assert_as<T>(x)
    println(t.a, t.b)
    return x
}

function main() {
    let inner_t = f(nil)
    f(inner_t)
    should_panic(p1)
}

function p1() {
    let outer_t = T { a: 5, b: 7 }
    f(outer_t)
}

function should_panic(f: () -> unit) {
    defer function() {
        if recover() == nil {
            panic("function should panic")
        }
    }()
    f()
}
