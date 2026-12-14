// errorcheck
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug030.x
module main

function main() {
    let mutable x: integer = 0
    x = 0
    _ = x
}
