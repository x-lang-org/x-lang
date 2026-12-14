// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug013.x
module main

function main() {
    let cu0: uint16 = '\u1234'
    let c_u1: uint32 = '\U00101234'
    (_, _) = (cu0, c_u1)
}
