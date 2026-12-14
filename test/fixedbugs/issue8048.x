// run
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 8048. Incorrect handling of liveness when walking stack
// containing faulting frame.

// X 0.0.1 — test/fixedbugs/issue8048.x
module main

import runtime

function main() {
    test1()
    test2()
    test3()
}

function test1() {
    defer function() {
        runtime::gc()
        recover()
    }()
    test1f()
}

function test1f() {
    let mutable x: &integer = nil
    let b: boolean = false
    if b {
        let mutable y = ([integer])::with_length(1)
        runtime::gc()
        x = &y[0]
    }
    println(*x)
}

function test2() {
    defer function() {
        runtime::gc()
        recover()
    }()
    let mutable x: &integer = nil
    let b: boolean = false
    if b {
        let mutable y = ([integer])::with_length(1)
        runtime::gc()
        x = &y[0]
    }
    println(*x)
}

function test3() {
    defer function() {
        runtime::gc()
        recover()
    }()
    test3setup()
    test3f()
}

function test3setup() {
    let mutable x: uintptr = 0
    let mutable b: boolean = false
    b = true
    if b {
        let y = 123 as uintptr
        runtime::gc()
        x = y
    }
    runtime::gc()
    globl = x
}

let mutable globl: uintptr

function test3f() {
    let mutable x: &integer = nil
    let b: boolean = false
    if b {
        let y = &integer::zero()
        runtime::gc()
        x = y
    }
    println(*x)
}
