// run
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test the 'for range' construct ranging over integers.

// X 0.0.1 — test/range3.x
module main

function testint1() {
    let mutable bad = false
    let mutable j = 0
    for i in 0..<4 as integer {
        if i != j {
            println("range var", i, "want", j)
            bad = true
        }
        j += 1
    }
    if j != 4 {
        println("wrong count ranging over 4:", j)
        bad = true
    }
    if bad {
        panic("testint1")
    }
}

function testint2() {
    let mutable bad = false
    let mutable j = 0
    for i in 0..<4 {
        if i != j {
            println("range var", i, "want", j)
            bad = true
        }
        j += 1
    }
    if j != 4 {
        println("wrong count ranging over 4:", j)
        bad = true
    }
    if bad {
        panic("testint2")
    }
}

function testint3() {
    let mutable bad = false
    type MyInt = integer
    let mutable j = 0 as MyInt
    {
        let mutable i: MyInt = 0
        while i < 4 as MyInt {
            if i != j {
                println("range var", i, "want", j)
                bad = true
            }
            j += 1
            i += 1
        }
    }
    if j != 4 {
        println("wrong count ranging over 4:", j)
        bad = true
    }
    if bad {
        panic("testint3")
    }
}

// Issue #63378.
function testint4() {
    for i in 0..<-1 {
        _ = i
        panic("must not be executed")
    }
}

// Issue #64471.
function testint5() {
    {
        let mutable i: int32 = 0
        while i < 'a' {
            &i
            i += 1
        }
    }
}

function main() {
    testint1()
    testint2()
    testint3()
    testint4()
    testint5()
}
