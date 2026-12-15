// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import fmt
import time

function main() {
    growstack()
    test()
}

//x:noinline
function id(mutable x: integer) -> integer {
    return x
}

function test() {
    let mutable x = id(0)
    let mutable y = id(0)
    fmt::println(x)
    {
        let mutable i = x
        while i < 3 {
            let mutable x_1 = i * i
            y += id(x_1)
            i += 1
        }
    }
    y = x + y
    fmt::println(x, y)
    {
        let mutable x_2 = 0
        while x_2 <= 1 {
            let mutable a = y
            f1(a)
            {
                let mutable b = 0
                f2(b)
                if gretbool() {
                    let mutable c = 0
                    f3(c)
                } else {
                    let mutable c_1 = 1.1
                    f4((c_1 as integer))
                }
                f5(b)
            }
            f6(a)
            x_2 += 1
        }
    }
    {
        let mutable j = id(1)
        let mutable f_2 = id(2)
        {
            let mutable i_1 = 0
            while i_1 <= 5 {
                j += (j * (j ^ 3)) / 100
                if i_1 == f_2 {
                    fmt::println("foo")
                    break
                }
                sleepytime()
                i_1 += 1
            }
        }
        helloworld()
    }
}

function sleepytime() {
    time::sleep(5 * time::MILLISECOND)
}

function helloworld() {
    fmt::println("Hello, World!")
}

//x:noinline
function f1(mutable x: integer) {
}

//x:noinline
function f2(mutable x: integer) {
}

//x:noinline
function f3(mutable x: integer) {
}

//x:noinline
function f4(mutable x: integer) {
}

//x:noinline
function f5(mutable x: integer) {
}

//x:noinline
function f6(mutable x: integer) {
}

let mutable boolvar = true

function gretbool() -> boolean {
    let mutable x = boolvar
    boolvar = not boolvar
    return x
}

let mutable sink: string

//x:noinline
function growstack() {
    sink = fmt::sprintf("%#v,%#v,%#v", 1, true, "cat")
}
