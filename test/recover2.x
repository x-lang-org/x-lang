// run
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test of recover for run-time errors.
// TODO(rsc):
//	null pointer accesses

// X 0.0.1 — test/recover2.x
module main

import strings

let x = ([byte])::with_length(10)

function main() {
    test1()
    test2()
    test3()
    test4()
    test5()
    test6()
    test7()
}

function must_recover(s: string) {
    let v = recover()
    if v == nil {
        panic("expected panic")
    }
    {
        let e = (assert_as<Error>(v)).error()
        if strings::index(e, s) < 0 {
            panic("want: " + s + "; have: " + e)
        }
    }
}

function test1() {
    defer must_recover("index")
    println(x[123])
}

function test2() {
    defer must_recover("slice")
    println(x[5..<15])
}

function test3() {
    defer must_recover("slice")
    let lo = 11
    let hi = 9
    println(x[lo..<hi])
}

function test4() {
    defer must_recover("interface")
    let x: any = 1
    println(assert_as<float32>(x))
}

export struct T {
    a: integer,
    b: integer,
    c: [integer],
}

function test5() {
    defer must_recover("uncomparable")
    let x = T {}
    let z: any = x
    println(z != z)
}

function test6() {
    defer must_recover("unhashable type main.T")
    let x = T {}
    let z: any = x
    let mutable m = ({any: integer})::new()
    m[z] = 1
}

function test7() {
    defer must_recover("divide by zero")
    let x: integer = 0
    let y: integer = 0
    println(x / y)
}
