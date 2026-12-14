// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/min.x
module main

import fmt

export interface Ordered = integer | int64 | float | string

function min<T: Ordered>(x: T, y: T) -> T {
    if x < y {
        return x
    }
    return y
}

function main() {
    const WANT = 2
    {
        let got = min<integer>(2, 3)
        if got != WANT {
            panic(fmt::sprintf("got %d, want %d", got, WANT))
        }
    }
    {
        let got = min(2, 3)
        if got != WANT {
            panic(fmt::sprintf("want %d, got %d", WANT, got))
        }
    }
    {
        let got = min<float>(3.5, 2.0)
        if got != WANT {
            panic(fmt::sprintf("got %d, want %d", got, WANT))
        }
    }
    {
        let got = min(3.5, 2.0)
        if got != WANT {
            panic(fmt::sprintf("got %d, want %d", got, WANT))
        }
    }
    const WANT2 = "ay"
    {
        let got = min<string>("bb", "ay")
        if got != WANT2 {
            panic(fmt::sprintf("got %d, want %d", got, WANT2))
        }
    }
    {
        let got = min("bb", "ay")
        if got != WANT2 {
            panic(fmt::sprintf("got %d, want %d", got, WANT2))
        }
    }
}
