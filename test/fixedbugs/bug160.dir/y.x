// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug160.dir/y.x
module main

import os
import "./x"

function main() {
    if x::zero != 0 {
        println("x.Zero = ", x::zero)
        os::exit(1)
    }
    if x::ten != 10 {
        println("x.Ten = ", x::ten)
        os::exit(1)
    }
}
