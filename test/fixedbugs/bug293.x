// run
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// https://golang.org/issue/846

// X 0.0.1 — test/fixedbugs/bug293.x
module main

function x() -> (integer, boolean) {
    let mutable a: integer = 0
    let mutable b: boolean = false
    defer function() {
        a += 1
    }()
    (a, b) = y()
    return (a, b)
}

function x2() -> (integer, boolean) {
    let mutable a: integer = 0
    defer function() {
        a += 1
    }()
    return y()
}

function y() -> (integer, boolean) {
    return (4, false)
}

function main() {
    {
        let (a, _) = x()
        if a != 5 {
            println("BUG", a)
        }
    }
    {
        let (a, _) = x2()
        if a != 5 {
            println("BUG", a)
        }
    }
}
