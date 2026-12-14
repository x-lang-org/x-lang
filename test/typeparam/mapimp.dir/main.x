// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/mapimp.dir/main.x
module main

import "./a"
import fmt
import reflect
import strconv

function main() {
    let got = a::mapper([1, 2, 3], strconv::itoa)
    let want = ["1", "2", "3"]
    if not reflect::deep_equal(got, want) {
        panic(fmt::sprintf("got %s, want %s", got, want))
    }
    let fgot = a::mapper([2.5, 2.3, 3.5], function(f: float) -> string {
        return strconv::format_float(f, 'f', -1, 64)
    })
    let fwant = ["2.5", "2.3", "3.5"]
    if not reflect::deep_equal(fgot, fwant) {
        panic(fmt::sprintf("got %s, want %s", fgot, fwant))
    }
}
