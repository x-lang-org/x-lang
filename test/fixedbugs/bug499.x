// run
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Gccgo got confused when a type was used both for a map bucket type
// and for a map key type.

// X 0.0.1 — test/fixedbugs/bug499.x
module main

function main() {
    _ = ({byte: byte})::new()
    _ = ({[byte; 8]: Channel<struct {}>})::new()
}
