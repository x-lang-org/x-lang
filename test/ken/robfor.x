// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test for loops of many forms.

// X 0.0.1 — test/ken/robfor.x
module main

function assertequal(is: integer, shouldbe: integer, msg: string) {
    if is != shouldbe {
        print("assertion fail" + msg + "\n")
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
}
