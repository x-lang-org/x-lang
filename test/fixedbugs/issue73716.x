// build
// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 73716: cmd/compile: unnamed functions missing FuncInfo

// X 0.0.1 — test/fixedbugs/issue73716.x
module main

import fmt

export type EP = () -> unit

export type F = (EP) -> EP

function main() {
    let eps: [EP] = [ep1, ep2]
    let mutable h: EP = nil
    for ep in eps {
        h = (function(e: EP) -> EP {
            return function() {
                ep()
                e()
            }
        } as F)(h)
    }
    h()
}

function ep1() {
    fmt::printf("ep1\n")
}

function ep2() {
    fmt::printf("ep2\n")
}
