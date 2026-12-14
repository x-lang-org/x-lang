// run
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue42876.x
module main

let x = ([int32; 4]) { -0x7fffffff, 0x7fffffff, 2, 4 }

function main() {
    if x[0] > x[1] {
        panic("fail 1")
    }
    if x[2] & x[3] < 0 {
        panic("fail 2")
    }
}
