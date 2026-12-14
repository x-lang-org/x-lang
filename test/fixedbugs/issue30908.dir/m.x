// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue30908.dir/m.x
module main

import os
import "./b"

function main() {
    let seed = "some things are better"
    let bsl = seed as [byte]
    b::call_read_values("/dev/null")
    let (vals, err) = b::read_values(bsl)
    if vals["better"] != seed or err != nil {
        os::exit(1)
    }
}
