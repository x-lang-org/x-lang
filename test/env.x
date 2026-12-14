// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that environment variables are accessible through
// package os.

// X 0.0.1 — test/env.x
module main

import os
import runtime

function main() {
    let mutable ga = os::getenv("PATH")
    if runtime::GOOS == "plan9" {
        ga = os::getenv("path")
    }
    if ga == "" {
        print("PATH is empty\n")
        os::exit(1)
    }
    let xxx = os::getenv("DOES_NOT_EXIST")
    if xxx != "" {
        print("$DOES_NOT_EXIST=", xxx, "\n")
        os::exit(1)
    }
}
