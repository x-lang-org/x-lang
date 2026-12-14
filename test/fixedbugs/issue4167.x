// run
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 4167: inlining of a (*T).Method expression taking
// its arguments from a multiple return breaks the compiler.

// X 0.0.1 — test/fixedbugs/issue4167.x
module main

type Pa = [integer]

type P = integer

function (this: &Pa).func1() -> (&P, integer) {
    let mutable v: &P = nil
    let mutable c: integer = 0
    for _ in 0..<(*this).length() {
        c += 1
    }
    v = (&c) as &P
    return (v, c)
}

function (mutable this: &Pa).func2() -> P {
    return (&P)::func3(this.func1())
}

function (this: &P).func3(f: integer) -> P {
    return *this
}

function (mutable this: &Pa).func2dots() -> P {
    return (&P)::func3(this.func1())
}

function (this: &P).func3dots(f: [integer]...) -> P {
    return *this
}

function main() {
    let mutable arr = Pa::with_length(13)
    let mutable length = arr.func2()
    if length as integer != arr.length() {
        panic("length != len(arr)")
    }
    length = arr.func2dots()
    if length as integer != arr.length() {
        panic("length != len(arr)")
    }
}
