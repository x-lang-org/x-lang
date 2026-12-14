// run
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Some uses of zeroed constants in non-assignment
// expressions broke with our more aggressive zeroing
// of assignments (internal compiler errors).

// X 0.0.1 — test/fixedbugs/issue8947.x
module main

function f1() {
    type T = [integer; 2]
    let p = T { 0, 1 }
    when p is {
        T { 0, 0 } => {
            panic("wrong1")
        }
        T { 0, 1 } => {
        }
        _ => {
            panic("wrong2")
        }
    }
    if p == T { 0, 0 } {
        panic("wrong3")
    } else if p == T { 0, 1 } {
    } else {
        panic("wrong4")
    }
}

export struct T {
    export v: integer,
}

export let x = T {}.v

function f2() {
    let x_1 = T {}.v
    if x_1 != 0 {
        panic("wrongx")
    }
    if x != 0 {
        panic("wrongX")
    }
}

function main() {
    f1()
    f2()
}
