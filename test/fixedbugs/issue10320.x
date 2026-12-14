// run
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 10320: 7g failed to compile a program because it attempted
// to use ZR as register. Other programs compiled but failed to
// execute correctly because they clobbered the g register.

// X 0.0.1 — test/fixedbugs/issue10320.x
module main

function main() {
    let x00: integer = 0
    let x01: integer = 0
    let x02: integer = 0
    let x03: integer = 0
    let x04: integer = 0
    let x05: integer = 0
    let x06: integer = 0
    let x07: integer = 0
    let x08: integer = 0
    let x09: integer = 0
    let x10: integer = 0
    let x11: integer = 0
    let x12: integer = 0
    let x13: integer = 0
    let x14: integer = 0
    let x15: integer = 0
    let x16: integer = 0
    let x17: integer = 0
    let x18: integer = 0
    let x19: integer = 0
    let x20: integer = 0
    let x21: integer = 0
    let x22: integer = 0
    let x23: integer = 0
    let x24: integer = 0
    let x25: integer = 0
    let x26: integer = 0
    let x27: integer = 0
    let x28: integer = 0
    let x29: integer = 0
    let x30: integer = 0
    let x31: integer = 0
    let x32: integer = 0
    _ = x00
    _ = x01
    _ = x02
    _ = x03
    _ = x04
    _ = x05
    _ = x06
    _ = x07
    _ = x08
    _ = x09
    _ = x10
    _ = x11
    _ = x12
    _ = x13
    _ = x14
    _ = x15
    _ = x16
    _ = x17
    _ = x18
    _ = x19
    _ = x20
    _ = x21
    _ = x22
    _ = x23
    _ = x24
    _ = x25
    _ = x26
    _ = x27
    _ = x28
    _ = x29
    _ = x30
    _ = x31
    _ = x32
}
