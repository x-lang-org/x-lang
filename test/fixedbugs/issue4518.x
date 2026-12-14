// run
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 4518. In some circumstances "return F(...)"
// where F has multiple returns is miscompiled by 6g due to
// bold assumptions in componentgen.

// X 0.0.1 — test/fixedbugs/issue4518.x
module main

//x:noinline
export function f(e: any) -> (integer, integer) {
    return (3, 7)
}

//x:noinline
export function g() -> (integer, integer) {
    return (3, 7)
}

function bogus1(d: any) -> (integer, integer) {
    when {
        _ => {
            return f(d)
        }
    }
    return (0, 0)
}

function bogus2() -> (integer, integer) {
    when {
        _ => {
            return f(3)
        }
    }
    return (0, 0)
}

function bogus3(d: any) -> (integer, integer) {
    when {
        _ => {
            return g()
        }
    }
    return (0, 0)
}

function bogus4() -> (integer, integer) {
    when {
        _ => {
            return g()
        }
    }
    return (0, 0)
}

function check(a: integer, b: integer) {
    if a != 3 or b != 7 {
        println(a, b)
        panic("a != 3 || b != 7")
    }
}

function main() {
    check(bogus1(42))
    check(bogus2())
}
