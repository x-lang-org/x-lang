// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug060.x
module main

import os

function main() {
    let mutable m = ({integer: integer})::new()
    m[0] = 0
    m[0] += 1
    if m[0] != 1 {
        print("map does not increment\n")
        os::exit(1)
    }
}
