// run
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue7050.x
module main

import fmt
import os

function main() {
    let (_, err) = os::stdout.write(nil)
    if err != nil {
        fmt::printf("BUG: os.Stdout.Write(nil) = %v\n", err)
    }
}
