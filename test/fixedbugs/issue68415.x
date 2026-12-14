// run -gcflags=all=-d=checkptr
// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue68415.x
module main

import regexp
import unique

let data_file_regexp = regexp::must_compile("^data\\.\\d+\\.bin$")

function main() {
    _ = data_file_regexp
    unique::make("")
}
