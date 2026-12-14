// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug070.x
module main

import fmt

function main() {
    let mutable i: integer = 0
    let mutable k: integer = 0
    let mutable r: string = ""
    label 'outer:
    k = 0
    while k < 2 {
        r += fmt::sprintln("outer loop top k", k)
        if k != 0 {
            panic("k not zero")
        }
        {
            i = 0
            while i < 2 {
                if i != 0 {
                    panic("i not zero")
                }
                r += fmt::sprintln("inner loop top i", i)
                if true {
                    r += "do break\n"
                    break 'outer
                }
                i += 1
            }
        }
        k += 1
    }
    r += "broke\n"
    let expect = "outer loop top k 0\ninner loop top i 0\ndo break\nbroke\n"
    if r != expect {
        panic(r)
    }
}
