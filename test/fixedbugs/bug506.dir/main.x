// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug506.dir/main.x
module main

import fmt
import "./a"

let v = a::S {}

function main() {
    let want = "{{ 0}}"
    {
        let got = fmt::sprint(v.f)
        if got != want {
            panic(got)
        }
    }
}
