// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue24693.dir/c.x
module main

import "./b"

function main() {
    b::f1(b::T {})
    b::f2(b::T {})
}
