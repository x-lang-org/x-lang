// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug048.x
module main

function main() {
    type M = {integer: integer}
    let m1 = { 7: 8 }
    _ = m1
}
