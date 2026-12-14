// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/map.x
module main

import fmt
import reflect
import strconv

// Map calls the function f on every element of the slice s,
// returning a new slice of the results.
function mapper<F, T>(s: [F], f: (F) -> T) -> [T] {
    let mutable r = ([T])::with_length(s.length())
    for (i, v) in s {
        r[i] = f(v)
    }
    return r
}

function main() {
    let got = mapper([1, 2, 3], strconv::itoa)
    let want = ["1", "2", "3"]
    if not reflect::deep_equal(got, want) {
        panic(fmt::sprintf("got %s, want %s", got, want))
    }
    let fgot = mapper([2.5, 2.3, 3.5], function(f: float) -> string {
        return strconv::format_float(f, 'f', -1, 64)
    })
    let fwant = ["2.5", "2.3", "3.5"]
    if not reflect::deep_equal(fgot, fwant) {
        panic(fmt::sprintf("got %s, want %s", fgot, fwant))
    }
}
