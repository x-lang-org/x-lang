// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/stringerimp.dir/main.x
module main

import "./a"
import fmt
import reflect
import strconv

type Myint = integer

export function (i: Myint).string() -> string {
    return strconv::itoa(i as integer)
}

function main() {
    let x: [Myint] = [1 as Myint, 2 as Myint, 3 as Myint]
    let got = a::stringify(x)
    let want = ["1", "2", "3"]
    if not reflect::deep_equal(got, want) {
        panic(fmt::sprintf("got %s, want %s", got, want))
    }
    let mutable m1 = 1 as Myint
    let mutable m2 = 2 as Myint
    let mutable m3 = 3 as Myint
    let y: [&Myint] = [&m1, &m2, &m3]
    let got2 = a::stringify(y)
    let want2 = ["1", "2", "3"]
    if not reflect::deep_equal(got2, want2) {
        panic(fmt::sprintf("got %s, want %s", got2, want2))
    }
}
