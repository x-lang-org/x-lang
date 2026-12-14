// run
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue78641.x
module main

const INT_SIZE = 32 << (~(0 as uint) >> 63)

const MIN_INT = -1 << (INT_SIZE - 1)

function main() {
    f()
}

function f() {
    {
        let mutable i = 0
        loop {
            if i < 0 {
                return
            }
            i += MIN_INT
        }
    }
    panic("unreachable")
}
