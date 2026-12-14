// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/fact.x
module main

import fmt

function fact<T>(n: T) -> T {
    if n == 1 {
        return 1
    }
    return n * fact(n - 1)
}

function main() {
    const WANT = 120
    {
        let got = fact(5)
        if got != WANT {
            panic(fmt::sprintf("got %d, want %d", got, WANT))
        }
    }
    {
        let got = fact<int64>(5)
        if got != WANT {
            panic(fmt::sprintf("got %d, want %d", got, WANT))
        }
    }
    {
        let got = fact(5.0)
        if got != WANT {
            panic(fmt::sprintf("got %f, want %f", got, WANT))
        }
    }
}
