// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue5105.dir/b.x
module main

import "./a"

export let b = ([string; 2]) { "world", "hello" }

function main() {
    if a::a[0] != b[1] {
        panic("bad hello")
    }
}
