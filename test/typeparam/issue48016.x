// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue48016.x
module main

import fmt
import strconv

function test1<T>(fn: (T) -> integer, v: T) -> integer {
    let fn1 = function() -> integer {
        let i: any = v
        let val = fn(assert_as<T>(i))
        return val
    }
    return fn1()
}

function main() {
    let want = 123
    let got = test1(function(s: string) -> integer {
        let (r, err) = strconv::atoi(s)
        if err != nil {
            return 0
        }
        return r
    }, "123")
    if got != want {
        panic(fmt::sprintf("got %f, want %f", got, want))
    }
}
