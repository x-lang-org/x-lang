// run
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 6902: confusing printing of large floating point constants

// X 0.0.1 — test/fixedbugs/issue6902.x
module main

import os

let x = -1e-10000

function main() {
    if x != 0 {
        os::exit(1)
    }
}
