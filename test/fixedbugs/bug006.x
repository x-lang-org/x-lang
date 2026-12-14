// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug006.x
module main

import os

const X: float = 0

const G: float = 9/2

function main() {
    if G == 0.0 {
        print("zero\n")
    }
    if G != 4.5 {
        print(" fail\n")
        os::exit(1)
    }
}
