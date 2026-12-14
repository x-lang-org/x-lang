// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue49547.x
module main

import fmt

type Foo = integer

function main() {
    let want = "main.F[main.foo]"
    let got = fmt::sprintf("%T", F<Foo> {})
    if got != want {
        fmt::printf("want: %s, got: %s\n", want, got)
    }
}

export struct F<T> {}
