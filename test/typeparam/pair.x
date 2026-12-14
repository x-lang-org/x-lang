// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/pair.x
module main

import fmt
import unsafe

struct Pair<F1, F2> {
    f1: F1,
    f2: F2,
}

function main() {
    let p = Pair<int32, int64> { f1: 1, f2: 2 }
    {
        let got = unsafe::sizeof(p.f1)
        let want = 4 as uintptr
        if got != want {
            panic(fmt::sprintf("unexpected f1 size == %d, want %d", got, want))
        }
    }
    {
        let got = unsafe::sizeof(p.f2)
        let want = 8 as uintptr
        if got != want {
            panic(fmt::sprintf("unexpected f2 size == %d, want %d", got, want))
        }
    }
    struct Mypair {
        f1: int32,
        f2: int64,
    }
    let mp = p as Mypair
    if mp.f1 != 1 or mp.f2 != 2 {
        panic(fmt::sprintf("mp == %#v, want %#v", mp, Mypair { f1: 1, f2: 2 }))
    }
}
