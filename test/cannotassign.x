// errorcheck
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test "cannot assign" errors

// X 0.0.1 — test/cannotassign.x
module main

function main() {
    let mutable s: string = "hello"
    s[1..<2] = "a"
    s[3] = "b"
    const N: integer = 1
    const CS: string = "hello"
    N = 2
    CS = "hi"
    true = false
    let mutable m: {integer: struct { n: integer }} = nil
    m[0].n = 7
    1 = 7
    "hi" = 7
    nil = 7
    "".length() = 7
    nil as [integer] = nil
    let x: integer = 7
    x + 1 = 7
}
