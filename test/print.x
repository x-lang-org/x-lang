// run
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test internal print routines that are generated
// by the print builtin.  This test is not exhaustive,
// we're just checking that the formatting is correct.

// X 0.0.1 — test/print.x
module main

function main() {
    println(nil as any)
    println(nil as interface { private function f() })
    println(nil as {integer: integer})
    println(nil as [integer])
    println((-7) as int64)
    println(7 as uint64)
    println(7 as uint32)
    println(7 as uint16)
    println(7 as uint8)
    println(7 as uint)
    println(7 as uintptr)
    println(8.0)
    println(complex(9.0, 10.0))
    println(true)
    println(false)
    println("hello")
    println("one", "two")
    defer println(nil as any)
    defer println(nil as interface { private function f() })
    defer println(nil as {integer: integer})
    defer println(nil as [integer])
    defer println((-11) as int64)
    defer println(12 as uint64)
    defer println(12 as uint32)
    defer println(12 as uint16)
    defer println(12 as uint8)
    defer println(12 as uint)
    defer println(12 as uintptr)
    defer println(13.0)
    defer println(complex(14.0, 15.0))
    defer println(true)
    defer println(false)
    defer println("hello")
    defer println("one", "two")
}
