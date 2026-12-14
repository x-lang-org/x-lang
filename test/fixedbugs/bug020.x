// compile
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug020.x
module main

let mutable digits: string

function putint(mutable buf: [byte], i: integer, base: integer, val: integer, digits: string) {
    buf[i] = digits[val]
}

function main() {
}
