// skip
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue9862.x
module main

let mutable a: [byte; 1 << 31 - 1024]

function main() {
    if a[0] != 0 {
        panic("bad array")
    }
}
