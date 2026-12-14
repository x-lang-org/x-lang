// run
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue62203.x
module main

import fmt
import maps

function main() {
    let mutable m = ({string: struct {}})::new()
    {
        let mutable i = 0
        while i < 48 {
            m[fmt::sprintf("%d", i)] = struct {}
            i += 1
        }
    }
    m["foo"] = struct {}
    m.remove("foo")
    _ = maps::clone(m)
}
