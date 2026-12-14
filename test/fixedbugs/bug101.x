// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug101.x
module main

let a = [1, 2, 3]

function main() {
    if a.length() != 3 {
        panic("array len")
    }
    if a[0] != 1 or a[1] != 2 or a[2] != 3 {
        panic("array contents")
    }
}
