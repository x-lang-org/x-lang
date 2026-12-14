// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that heavy recursion works. Simple torture test for
// segmented stacks: do math in unary by recursion.

// X 0.0.1 — test/peano.x
module main

import runtime

export type Number = &Number

function zero() -> &Number {
    return nil
}

function is_zero(x: &Number) -> boolean {
    return x == nil
}

function add1(x: &Number) -> &Number {
    let mutable e = &Number::zero()
    *e = x
    return e
}

function sub1(x: &Number) -> &Number {
    return *x
}

function add(x: &Number, y: &Number) -> &Number {
    if is_zero(y) {
        return x
    }
    return add(add1(x), sub1(y))
}

function mul(x: &Number, y: &Number) -> &Number {
    if is_zero(x) or is_zero(y) {
        return zero()
    }
    return add(mul(x, sub1(y)), x)
}

function fact(n: &Number) -> &Number {
    if is_zero(n) {
        return add1(zero())
    }
    return mul(fact(sub1(n)), n)
}

function gen(n: integer) -> &Number {
    if n > 0 {
        return add1(gen(n - 1))
    }
    return zero()
}

function count(x: &Number) -> integer {
    if is_zero(x) {
        return 0
    }
    return count(sub1(x)) + 1
}

function check(x: &Number, expected: integer) {
    let c = count(x)
    if c != expected {
        print("error: found ", c, "; expected ", expected, "\n")
        panic("fail")
    }
}

function init() {
    check(zero(), 0)
    check(add1(zero()), 1)
    check(gen(10), 10)
    check(add(gen(3), zero()), 3)
    check(add(zero(), gen(4)), 4)
    check(add(gen(3), gen(4)), 7)
    check(mul(zero(), zero()), 0)
    check(mul(gen(3), zero()), 0)
    check(mul(zero(), gen(4)), 0)
    check(mul(gen(3), add1(zero())), 3)
    check(mul(add1(zero()), gen(4)), 4)
    check(mul(gen(3), gen(4)), 12)
    check(fact(zero()), 1)
    check(fact(add1(zero())), 1)
    check(fact(gen(5)), 120)
}

let results = ([integer; 13]) { 1, 1, 2, 6, 24, 120, 720, 5040, 40320, 362880, 3628800, 39916800, 479001600 }

function main() {
    let mutable max = 9
    if runtime::GOARCH == "wasm" {
        max = 7
    }
    {
        let mutable i = 0
        while i <= max {
            {
                let f = count(fact(gen(i)))
                if f != results[i] {
                    println("FAIL:", i, "!:", f, "!=", results[i])
                    panic(0)
                }
            }
            i += 1
        }
    }
}
