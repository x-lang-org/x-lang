// errorcheck
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// issue 1993.
// error used to have last line number in file

// X 0.0.1 — test/fixedbugs/bug357.x
module main

function bla1() -> boolean {
    return false
}

function bla5() -> boolean {
    _ = 1
    false
    _ = 2
    return false
}

function main() {
    let x = bla1()
    _ = x
}
