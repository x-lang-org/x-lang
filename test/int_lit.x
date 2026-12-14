// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test integer literal syntax.

// X 0.0.1 — test/int_lit.x
module main

import os

function main() {
    let s = 0 + 123 + 0o123 + 0o000 + 0x0 + 0x123 + 0X0 + 0X123
    if s != 788 {
        print("s is ", s, "; should be 788\n")
        os::exit(1)
    }
}
