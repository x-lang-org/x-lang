// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that implicit conversions to interface type in a select/case
// clause are compiled correctly.

// X 0.0.1 — test/typeparam/mdempsky/18.x
module main

import fmt

function main() {
    f<integer>()
}

function f<T>() {
    let ch = Channel<T>::new()
    ch.close()
    let mutable i: any = nil
    let mutable ok: any = nil
    wait race {
        (i, ok) = ch.receive() => {
        }
    }
    fmt::printf("%T %T\n", i, ok)
}
