// run
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Check the text of the panic that comes from
// a nil pointer passed to automatically generated method wrapper.

// X 0.0.1 — test/fixedbugs/issue19040.x
module main

import fmt

export type T = integer

export interface I {
    function f()
}

export function (t: T).f() {
}

let mutable t: &T

let i: I = t

function main() {
    defer function() {
        let got = (assert_as<Error>(recover())).error()
        let want = "value method main.T.F called using nil *T pointer"
        if got != want {
            fmt::printf("panicwrap error text:\n\t%q\nwant:\n\t%q\n", got, want)
        }
    }()
    i.f()
}
