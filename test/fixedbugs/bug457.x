// run
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 4197: growing a slice of zero-width elements
// panics on a division by zero.

// X 0.0.1 — test/fixedbugs/bug457.x
module main

function main() {
    let mutable x: [struct {}] = nil
    x = x.appending(struct {})
}
