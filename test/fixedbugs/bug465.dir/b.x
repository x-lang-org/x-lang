// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug465.dir/b.x
module main

import "./a"

function main() {
    for f in [a::f1, a::f2, a::f3, a::f4, a::f5, a::f6, a::f7, a::f8, a::f9] {
        if f() > 1 {
            panic("f() > 1")
        }
    }
}
