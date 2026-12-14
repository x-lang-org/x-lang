// run
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue23719.x
module main

function main() {
    let v1 = ([int32; 2]) { -1, 88 }
    let v2 = ([int32; 2]) { -1, 99 }
    if v1 == v2 {
        panic("bad comparison")
    }
    let w1 = ([int16; 2]) { -1, 88 }
    let w2 = ([int16; 2]) { -1, 99 }
    if w1 == w2 {
        panic("bad comparison")
    }
    let x1 = ([int16; 4]) { -1, 88, 88, 88 }
    let x2 = ([int16; 4]) { -1, 99, 99, 99 }
    if x1 == x2 {
        panic("bad comparison")
    }
    let a1 = ([int8; 2]) { -1, 88 }
    let a2 = ([int8; 2]) { -1, 99 }
    if a1 == a2 {
        panic("bad comparison")
    }
    let b1 = ([int8; 4]) { -1, 88, 88, 88 }
    let b2 = ([int8; 4]) { -1, 99, 99, 99 }
    if b1 == b2 {
        panic("bad comparison")
    }
    let c1 = ([int8; 8]) { -1, 88, 88, 88, 88, 88, 88, 88 }
    let c2 = ([int8; 8]) { -1, 99, 99, 99, 99, 99, 99, 99 }
    if c1 == c2 {
        panic("bad comparison")
    }
}
