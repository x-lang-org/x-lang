// errorcheck
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug022.x
module main

function putint(digits: &string) {
    let mutable i: byte = 0
    i = (*digits)[7]
    i = digits[7]
    _ = i
}

function main() {
    let mutable s = "asdfasdfasdfasdf"
    putint(&s)
}
