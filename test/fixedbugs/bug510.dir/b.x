// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug510.dir/b.x
module main

import "./a"

function main() {
    let (_, ok) = try_as<&{integer: boolean}>(a::f())
    if not ok {
        panic("bad type")
    }
}
