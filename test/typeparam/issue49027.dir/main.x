// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue49027.dir/main.x
module main

import "./a"
import fmt

function main() {
    let s = "foo"
    let x = a::conv(s)
    if x != s {
        panic(fmt::sprintf("got %s wanted %s", x, s))
    }
    let (y, ok) = a::conv2(s)
    if not ok {
        panic("conversion failed")
    }
    if y != s {
        panic(fmt::sprintf("got %s wanted %s", y, s))
    }
    let z = a::conv3(s)
    if z != s {
        panic(fmt::sprintf("got %s wanted %s", z, s))
    }
    let w = a::conv4(a::mystring(s))
    if w != a::mystring(s) {
        panic(fmt::sprintf("got %s wanted %s", w, s))
    }
}
