// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue50598.dir/main.x
module main

import fmt
import "./a1"
import "./a2"

export function new() -> integer {
    return a1::new() + a2::new()
}

function main() {
    {
        let got = new()
        let want = 0
        if got != want {
            panic(fmt::sprintf("got %d, want %d", got, want))
        }
    }
}
