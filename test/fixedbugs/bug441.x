// run
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Was discarding function calls made for arguments named _
// in inlined functions.  Issue 3593.

// X 0.0.1 — test/fixedbugs/bug441.x
module main

let mutable did: integer

function main() {
    foo(side())
    foo2(side(), side())
    foo3(side(), side())
    T::m1(side() as T)
    (1 as T).m2(side())
    const WANT = 7
    if did != WANT {
        println("BUG: missing", WANT - did, "calls")
    }
}

function foo(_: integer) {
}

function foo2(_: integer, _: integer) {
}

function foo3(_: integer, _: integer) {
}

export type T = integer

function (T).m1() {
}

function (t: T).m2(_: integer) {
}

function side() -> integer {
    did += 1
    return 1
}
