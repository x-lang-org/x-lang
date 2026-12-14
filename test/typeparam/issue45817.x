// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue45817.x
module main

import fmt

struct S<T> {
    a: T,
}

function (x: S<T>).f() -> T {
    return x.a
}

function main() {
    let x = S<integer> { a: 7 }
    let f = x.f
    {
        let got = f()
        let want = 7
        if got != want {
            panic(fmt::sprintf("got %d, want %d", got, want))
        }
    }
}
