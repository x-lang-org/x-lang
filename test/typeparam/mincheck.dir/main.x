// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/mincheck.dir/main.x
module main

import "./a"
import fmt

function main() {
    const WANT = 2
    {
        let got = a::min<integer>(2, 3)
        if got != WANT {
            panic(fmt::sprintf("got %d, want %d", got, WANT))
        }
    }
    {
        let got = a::min(2, 3)
        if got != WANT {
            panic(fmt::sprintf("want %d, got %d", WANT, got))
        }
    }
    {
        let got = a::min<float>(3.5, 2.0)
        if got != WANT {
            panic(fmt::sprintf("got %d, want %d", got, WANT))
        }
    }
    {
        let got = a::min(3.5, 2.0)
        if got != WANT {
            panic(fmt::sprintf("got %d, want %d", got, WANT))
        }
    }
    const WANT2 = "ay"
    {
        let got = a::min<string>("bb", "ay")
        if got != WANT2 {
            panic(fmt::sprintf("got %d, want %d", got, WANT2))
        }
    }
    {
        let got = a::min("bb", "ay")
        if got != WANT2 {
            panic(fmt::sprintf("got %d, want %d", got, WANT2))
        }
    }
}
