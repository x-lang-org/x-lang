// run
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue59367.x
module main

function main() {
    let b: [byte; 8] = ([byte; 8])::zero()
    let mutable one = 1 as uint8
    f16(&one, b[..<2])
    if b[1] != 1 {
        println("2-byte value lost")
    }
    f32(&one, b[..<4])
    if b[3] != 1 {
        println("4-byte value lost")
    }
    f64(&one, b[..<8])
    if b[7] != 1 {
        println("8-byte value lost")
    }
}

//x:noinline
function f16(p: &uint8, mutable b: [byte]) {
    _ = b[1]
    let x = *p
    let y = x as uint16
    b[0] = (y >> 8) as byte
    b[1] = y as byte
    nop()
    b[0] = (y >> 8) as byte
    b[1] = y as byte
}

//x:noinline
function f32(p: &uint8, mutable b: [byte]) {
    _ = b[3]
    let x = *p
    let y = x as uint32
    b[0] = (y >> 24) as byte
    b[1] = (y >> 16) as byte
    b[2] = (y >> 8) as byte
    b[3] = y as byte
    nop()
    b[0] = (y >> 24) as byte
    b[1] = (y >> 16) as byte
    b[2] = (y >> 8) as byte
    b[3] = y as byte
}

//x:noinline
function f64(p: &uint8, mutable b: [byte]) {
    _ = b[7]
    let x = *p
    let y = x as uint64
    b[0] = (y >> 56) as byte
    b[1] = (y >> 48) as byte
    b[2] = (y >> 40) as byte
    b[3] = (y >> 32) as byte
    b[4] = (y >> 24) as byte
    b[5] = (y >> 16) as byte
    b[6] = (y >> 8) as byte
    b[7] = y as byte
    nop()
    b[0] = (y >> 56) as byte
    b[1] = (y >> 48) as byte
    b[2] = (y >> 40) as byte
    b[3] = (y >> 32) as byte
    b[4] = (y >> 24) as byte
    b[5] = (y >> 16) as byte
    b[6] = (y >> 8) as byte
    b[7] = y as byte
}

//x:noinline
function nop() {
}
