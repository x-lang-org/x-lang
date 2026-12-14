// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/smallest.x
module main

import fmt

export interface Ordered = integer | int8 | int16 | int32 | int64 | uint | uint8 | uint16 | uint32 | uint64 | uintptr | float32 | float | string

export function smallest<T: Ordered>(s: [T]) -> T {
    let mutable r = s[0]
    for v in s[1..] {
        if v < r {
            r = v
        }
    }
    return r
}

function main() {
    let vec1 = [5.3, 1.2, 32.8]
    let vec2 = ["abc", "def", "aaa"]
    let want1 = 1.2
    {
        let got = smallest(vec1)
        if got != want1 {
            panic(fmt::sprintf("got %d, want %d", got, want1))
        }
    }
    let want2 = "aaa"
    {
        let got = smallest(vec2)
        if got != want2 {
            panic(fmt::sprintf("got %d, want %d", got, want2))
        }
    }
}
