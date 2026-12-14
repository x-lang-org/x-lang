// run
// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue75569.x
module main

function fff(mutable a: [integer], b: boolean, p: &integer, q: &integer) {
    label 'outer:
    let mutable n = a[0]
    a = a[1..]
    when n is {
        1 => {
            jump 'one
        }
        2 => {
            jump 'two
        }
        3 => {
            jump 'three
        }
        4 => {
            jump 'four
        }
    }
    label 'one:
    jump 'inner
    label 'two:
    jump 'outer
    label 'three:
    jump 'inner
    label 'four:
    jump 'inner_side_entry
    label 'inner:
    n = a[0]
    a = a[1..]
    when n is {
        1 => {
            jump 'outer
        }
        2 => {
            jump 'inner
        }
        3 => {
            jump 'inner_side_entry
        }
        _ => {
            return
        }
    }
    label 'inner_side_entry:
    n = a[0]
    a = a[1..]
    when n is {
        1 => {
            jump 'outer
        }
        2 => {
            jump 'inner
        }
        3 => {
            jump 'inner
        }
    }
    ggg(p, q)
    jump 'inner
}

let mutable b: boolean

function ggg(mutable p: &integer, mutable q: &integer) {
    let n = *p + 5
    if b {
        *q = 0
    }
    *p = n
}

function main() {
    let mutable x: integer = 0
    let mutable y: integer = 0
    fff([4, 4, 4], false, &x, &y)
    if x != 5 {
        panic(x)
    }
}
