// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/pairimp.dir/main.x
module main

import "./a"
import fmt
import unsafe

function main() {
    let p = a::Pair<int32, int64> { 1, 2 }
    {
        let got = unsafe::sizeof(p.field1)
        let want = 4 as uintptr
        if got != want {
            panic(fmt::sprintf("unexpected f1 size == %d, want %d", got, want))
        }
    }
    {
        let got = unsafe::sizeof(p.field2)
        let want = 8 as uintptr
        if got != want {
            panic(fmt::sprintf("unexpected f2 size == %d, want %d", got, want))
        }
    }
    struct Mypair {
        export field1: int32,
        export field2: int64,
    }
    let mp = p as Mypair
    if mp.field1 != 1 or mp.field2 != 2 {
        panic(fmt::sprintf("mp == %#v, want %#v", mp, Mypair { field1: 1, field2: 2 }))
    }
}
