// errorcheck
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug091.x
module main

function f1() {
    label 'exit:
    print("hi\n")
    jump 'exit
}

function f2() {
    const C = 1234
}

function f3() {
    let i = c
    _ = i
}

function main() {
    f3()
}
