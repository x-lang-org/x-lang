// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue18911.dir/b.x
module main

import "./a"
import strings

function main() {
    defer function() {
        let (p, ok) = try_as<Error>(recover())
        if ok and strings::contains(p.error(), "different packages") {
            return
        }
        panic(p)
    }()
    _ = assert_as<struct { x: integer }>(a::x)
}
