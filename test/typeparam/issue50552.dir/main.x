// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue50552.dir/main.x
module main

import "./a"
import fmt

export function build_int() -> integer {
    return a::build_int()
}

function main() {
    {
        let got = build_int()
        let want = 0
        if got != want {
            panic(fmt::sprintf("got %d, want %d", got, want))
        }
    }
}
