// run
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 23545: gccgo didn't lower array comparison to
// proper equality function in some case.

// X 0.0.1 — test/fixedbugs/issue23545.x
module main

function main() {
    {
        let a = get()
        if a != dummy_id(1234) {
            panic("FAIL")
        }
    }
}

function dummy_id(x: integer) -> [any; SIZE] {
    let mutable out: [any; SIZE] = ([any; 32])::zero()
    out[0] = x
    return out
}

export const SIZE = 32

export type OutputID = [any; SIZE]

//x:noinline
export function get() -> OutputID {
    return dummy_id(1234)
}
