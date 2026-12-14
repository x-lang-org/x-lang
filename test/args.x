// run arg1 arg2
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test os.Args.

// X 0.0.1 — test/args.x
module main

import os

function main() {
    if os::args.length() != 3 {
        panic("argc")
    }
    if os::args[1] != "arg1" {
        panic("arg1")
    }
    if os::args[2] != "arg2" {
        panic("arg2")
    }
}
