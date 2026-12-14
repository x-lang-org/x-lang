// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue4590.dir/prog.x
module main

import "./pkg1"
import "./pkg2"

function main() {
    if pkg1::t != pkg2::t {
        panic("pkg1.T != pkg2.T")
    }
    if pkg1::u != pkg2::u {
        panic("pkg1.U != pkg2.U")
    }
    if pkg1::v != pkg2::v {
        panic("pkg1.V != pkg2.V")
    }
    if pkg1::w != pkg2::w {
        panic("pkg1.W != pkg2.W")
    }
}
