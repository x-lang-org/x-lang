// errorcheck -lang=go1.17
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that incorrect expressions involving wrong anonymous interface
// do not generate panics in Type Stringer.
// Does not compile.

// X 0.0.1 — test/fixedbugs/issue11614.x
module main

export interface I = integer

function n() {
    i
}

function m() {
    /* unhandled *ast.InterfaceType */ ()
}

function main() {
}
