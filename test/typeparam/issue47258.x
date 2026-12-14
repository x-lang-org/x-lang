// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue47258.x
module main

import fmt

export interface Numeric = int32 | int64 | float | complex32

//x:noline
function inc<T: Numeric>(mutable x: T) -> T {
    x += 1
    return x
}

function main() {
    {
        let got = inc(5 as int32)
        let want = 6 as int32
        if got != want {
            panic(fmt::sprintf("got %d, want %d", got, want))
        }
    }
    {
        let got = inc(5 as float)
        let want = 6.0 as float
        if got != want {
            panic(fmt::sprintf("got %d, want %d", got, want))
        }
    }
    {
        let got = inc(5 as complex32)
        let want = 6.0 as complex32
        if got != want {
            panic(fmt::sprintf("got %d, want %d", got, want))
        }
    }
}
