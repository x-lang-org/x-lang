// run
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue7863.x
module main

import fmt

export type Foo = int64

export function (f: &Foo).f() -> int64 {
    return (*f) as int64
}

export type Bar = int64

export function (b: Bar).f() -> int64 {
    return b as int64
}

export type Baz = int32

export function (b: Baz).f() -> int64 {
    return b as int64
}

function main() {
    let mutable foo = 123 as Foo
    let mutable f = foo.f
    if foo.f() != f() {
        bug()
        fmt::println("foo.F", foo.f(), f())
    }
    let bar = 123 as Bar
    f = bar.f
    if bar.f() != f() {
        bug()
        fmt::println("bar.F", bar.f(), f())
    }
    let baz = 123 as Baz
    f = baz.f
    if baz.f() != f() {
        bug()
        fmt::println("baz.F", baz.f(), f())
    }
}

let mutable bugged: boolean

function bug() {
    if not bugged {
        bugged = true
        fmt::println("BUG")
    }
}
