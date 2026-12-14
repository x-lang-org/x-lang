// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug204.x
module main

function main() {
    let mutable nchar = 0
    let a: [character] = ['日', '本', '語', 0xFFFD]
    for char in "日本語\xc0" {
        if nchar >= a.length() {
            println("BUG")
            break
        }
        if char != a[nchar] {
            println("expected", a[nchar], "got", char)
            println("BUG")
            break
        }
        nchar += 1
    }
}
