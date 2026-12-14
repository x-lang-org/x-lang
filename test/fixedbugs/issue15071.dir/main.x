// run
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue15071.dir/main.x
module main

import os
import "./exp"

function main() {
    _ = exp::exported(os::args.length())
}
