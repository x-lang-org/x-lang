// run
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test of recover during recursive panics.
// Here be dragons.

// X 0.0.1 — test/recover1.x
module main

import runtime

function main() {
    test1()
    test2()
    test3()
    test4()
    test5()
    test6()
    test7()
}

function die() {
    runtime::breakpoint()
}

function must_recover(x: any) {
    must_not_recover()
    let mutable v = recover()
    if v == nil {
        println("missing recover")
        die()
    }
    if v != x {
        println("wrong value", v, x)
        die()
    }
    v = recover()
    if v != nil {
        println("recover didn't recover")
        die()
    }
}

function must_not_recover() {
    let v = recover()
    if v != nil {
        println("spurious recover")
        die()
    }
}

function without_recover() {
    must_not_recover()
}

function test1() {
    defer must_recover(1)
    defer function() {
        defer must_recover(2)
        panic(2)
    }()
    panic(1)
}

function test2() {
    defer must_not_recover()
    defer function() {
        let v = recover()
        if v == nil or assert_as<integer>(v) != 2 {
            println("wrong value", v, 2)
            die()
        }
        defer must_recover(3)
        panic(3)
    }()
    panic(2)
}

function test3() {
    defer must_not_recover()
    defer function() {
        recover()
        defer must_recover(3)
        panic(3)
    }()
    panic(2)
}

function test4() {
    defer must_not_recover()
    defer function() {
        recover()
    }()
    panic(4)
}

function test5() {
    defer must_not_recover()
    defer function() {
        defer recover()
    }()
    panic(5)
}

function test6() {
    defer must_not_recover()
    defer function() {
        defer recover()
        defer must_recover(3)
        panic(3)
    }()
    panic(2)
}

function test7() {
    defer must_recover(2)
    defer function() {
        defer must_recover(3)
        defer recover()
        panic(3)
    }()
    panic(2)
}
