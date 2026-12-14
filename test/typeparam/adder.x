// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/adder.x
module main

import fmt

export interface AddType = integer | int64 | string

// add can add numbers or strings
export function add<T: AddType>(a: T, b: T) -> T {
    return a + b
}

function main() {
    {
        let got = add(5, 3)
        let want = 8
        if got != want {
            panic(fmt::sprintf("got %d, want %d", got, want))
        }
    }
    {
        let got = add("ab", "cd")
        let want = "abcd"
        if got != want {
            panic(fmt::sprintf("got %d, want %d", got, want))
        }
    }
}
