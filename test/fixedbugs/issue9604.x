// run
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue9604.x
module main

let x: uint16 = 0xffff

let y: uint16 = 0xfffe

let a: uint16 = 0x7000

let b: uint16 = 0x9000

function main() {
    if ~x != 0 {
        panic("^uint16(0xffff) != 0")
    }
    if ~y != 1 {
        panic("^uint16(0xfffe) != 1")
    }
    if -x != 1 {
        panic("-uint16(0xffff) != 1")
    }
    if a + b != 0 {
        panic("0x7000+0x9000 != 0")
    }
}
