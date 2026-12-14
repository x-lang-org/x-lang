// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/absdiffimp2.dir/main.x
module main

import "./a"
import fmt

function main() {
    {
        let got = a::ordered_abs_difference(1.0, -2.0)
        let want = 3.0
        if got != want {
            panic(fmt::sprintf("got = %v, want = %v", got, want))
        }
    }
    {
        let got = a::ordered_abs_difference(-1.0, 2.0)
        let want = 3.0
        if got != want {
            panic(fmt::sprintf("got = %v, want = %v", got, want))
        }
    }
    {
        let got = a::ordered_abs_difference(-20, 15)
        let want = 35
        if got != want {
            panic(fmt::sprintf("got = %v, want = %v", got, want))
        }
    }
    {
        let got = a::complex_abs_difference(5.0 + 2.0i, 2.0 - 2.0i)
        let want = 5 + 0i
        if got != want {
            panic(fmt::sprintf("got = %v, want = %v", got, want))
        }
    }
    {
        let got = a::complex_abs_difference(2.0 - 2.0i, 5.0 + 2.0i)
        let want = 5 + 0i
        if got != want {
            panic(fmt::sprintf("got = %v, want = %v", got, want))
        }
    }
}
