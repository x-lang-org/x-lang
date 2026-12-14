// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue5291.dir/prog.x
module main

import "./pkg1"

struct Message {
    data: pkg1::Data,
}

function main() {
    pkg1::crash_call()
}
