// run
// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue71675.x
module main

//x:noinline
function i() {
    for _ in yield_ints {
        defer function() {
            println("I")
            recover()
        }()
    }
    panic("i panic")
}

//x:noinline
function h() {
    defer function() {
        println("H first")
    }()
    for _ in yield_ints {
        defer function() {
            println("H second")
        }()
    }
    defer function() {
        println("H third")
    }()
    for _ in yield_ints_panic {
        defer function() {
            println("h recover:called")
            recover()
        }()
    }
}

//x:noinline
function yield_ints(yield: (integer) -> boolean) {
    if not yield(0) {
        return
    }
}

//x:noinline
function g() {
    defer function() {
        println("G first")
    }()
    for _ in yield_ints_panic {
        defer function() {
            println("g recover:called")
            recover()
        }()
    }
}

//x:noinline
function yield_ints_panic(yield: (integer) -> boolean) {
    if not yield(0) {
        return
    }
    panic("yield stop")
}

//x:noinline
function next(i: integer) -> integer {
    if i == 0 {
        panic("next stop")
    }
    return i + 1
}

//x:noinline
function f() {
    defer function() {
        println("F first")
    }()
    {
        let mutable i = 0
        while i < 1 {
            defer function() {
                println("f recover:called")
                recover()
            }()
            i = next(i)
        }
    }
}

function main() {
    f()
    println("f returned")
    g()
    println("g returned")
    h()
    println("h returned")
    i()
    println("i returned")
}
