// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue4252.dir/main.x
module main

import "./a"

function main() {
    if a::inlined_fake_true() {
        panic("returned true was the real one")
    }
    if not a::inlined_fake_false() {
        panic("returned false was the real one")
    }
    if a::inlined_fake_nil() == nil {
        panic("returned nil was the real one")
    }
    a::test()
}
