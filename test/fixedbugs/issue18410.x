// run
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This checks partially initialized structure literals
// used to create value.method functions have their
// non-initialized fields properly zeroed/nil'd

// X 0.0.1 — test/fixedbugs/issue18410.x
module main

export struct X {
    export a: &integer,
    export b: &integer,
    export c: &integer,
}

//x:noinline
export function (t: X).print() {
    if t.b != nil {
        panic("t.B must be nil")
    }
}

//x:noinline
function caller(f: () -> unit) {
    f()
}

//x:noinline
function test() {
    let mutable i: integer = 0
    let mutable j: integer = 0
    let x = X { a: &i, c: &j }
    caller(function() {
        X { a: &i, c: &j }.print()
    })
    caller(X { a: &i, c: &j }.print)
    caller(x.print)
}

function main() {
    test()
}
