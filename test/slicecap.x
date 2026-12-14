// run
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/slicecap.x
module main

import unsafe

let hello = "hello"

let bytes: [byte] = [1, 2, 3, 4, 5]

let ints: [int32] = [1, 2, 3, 4, 5]

let five = 5

let ok = true

function not_ok() {
    if ok {
        println("BUG:")
        ok = false
    }
}

function check_string(desc: string, mutable s: string) {
    let p1 = *((&s) as unsafe::Pointer as &uintptr)
    let p2 = *((&hello) as unsafe::Pointer as &uintptr)
    if p1 - p2 >= 5 {
        not_ok()
        println("string", desc, "has invalid base")
    }
}

function check_bytes(desc: string, mutable s: [byte]) {
    let p1 = *((&s) as unsafe::Pointer as &uintptr)
    let p2 = *((&bytes) as unsafe::Pointer as &uintptr)
    if p1 - p2 >= 5 {
        println("byte slice", desc, "has invalid base")
    }
}

function check_ints(desc: string, mutable s: [int32]) {
    let p1 = *((&s) as unsafe::Pointer as &uintptr)
    let p2 = *((&ints) as unsafe::Pointer as &uintptr)
    if p1 - p2 >= 5 * 4 {
        println("int slice", desc, "has invalid base")
    }
}

function main() {
    {
        let x = hello
        check_string("x", x)
        check_string("x[5:]", x[5..])
        check_string("x[five:]", x[five..])
        check_string("x[5:five]", x[5..<five])
        check_string("x[five:5]", x[five..<5])
        check_string("x[five:five]", x[five..<five])
        check_string("x[1:][2:][2:]", x[1..][2..][2..])
        let y = x[4..]
        check_string("y[1:]", y[1..])
    }
    {
        let x = bytes
        check_bytes("x", x)
        check_bytes("x[5:]", x[5..])
        check_bytes("x[five:]", x[five..])
        check_bytes("x[5:five]", x[5..<five])
        check_bytes("x[five:5]", x[five..<5])
        check_bytes("x[five:five]", x[five..<five])
        check_bytes("x[1:][2:][2:]", x[1..][2..][2..])
        let y = x[4..]
        check_bytes("y[1:]", y[1..])
    }
    {
        let x = ints
        check_ints("x", x)
        check_ints("x[5:]", x[5..])
        check_ints("x[five:]", x[five..])
        check_ints("x[5:five]", x[5..<five])
        check_ints("x[five:5]", x[five..<5])
        check_ints("x[five:five]", x[five..<five])
        check_ints("x[1:][2:][2:]", x[1..][2..][2..])
        let y = x[4..]
        check_ints("y[1:]", y[1..])
    }
}
