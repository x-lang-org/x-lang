// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test for loops.

// X 0.0.1 — test/for.x
module main

function assertequal(is: integer, shouldbe: integer, msg: string) {
    if is != shouldbe {
        print("assertion fail", msg, "\n")
        panic(1)
    }
}

function main() {
    let mutable i: integer = 0
    let mutable sum: integer = 0
    i = 0
    loop {
        i = i + 1
        if i > 5 {
            break
        }
    }
    assertequal(i, 6, "break")
    sum = 0
    {
        let mutable i = 0
        while i <= 10 {
            sum = sum + i
            i += 1
        }
    }
    assertequal(sum, 55, "all three")
    sum = 0
    {
        let mutable i = 0
        while i <= 10 {
            sum = sum + i
            i += 1
        }
    }
    assertequal(sum, 55, "only two")
    sum = 0
    while sum < 100 {
        sum = sum + 9
    }
    assertequal(sum, 99 + 9, "only one")
    sum = 0
    {
        let mutable i = 0
        while i <= 10 {
            if i % 2 == 0 {
                i += 1
                continue
            }
            sum = sum + i
            i += 1
        }
    }
    assertequal(sum, 1 + 3 + 5 + 7 + 9, "continue")
    i = 0
    for _range_k in 0..<([struct {}; 5])::zero().length() {
        i = _range_k
    }
    assertequal(i, 4, " incorrect index value after range loop")
    i = 0
    let mutable a1: [struct {}; 5] = ([struct {}; 5])::zero()
    for _range_k in 0..<a1.length() {
        i = _range_k
        a1[i] = struct {}
    }
    assertequal(i, 4, " incorrect index value after array with zero size elem range clear")
    i = 0
    let mutable a2: [integer; 5] = ([integer; 5])::zero()
    for _range_k in 0..<a2.length() {
        i = _range_k
        a2[i] = 0
    }
    assertequal(i, 4, " incorrect index value after array range clear")
}
