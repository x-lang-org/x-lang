// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Check correctness of various closure corner cases
// that are expected to be inlined

// X 0.0.1 — test/closure5.dir/main.x
module main

import "./a"

function main() {
    if not a::g()()() {
        panic("FAIL")
    }
}
