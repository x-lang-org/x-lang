// compile
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 54638: composite literal assignment with
// alignment > PtrSize causes ICE.

// X 0.0.1 — test/fixedbugs/issue54638.x
module p

import sync.atomic

export struct S {
    l: any,
}

export struct T {
    export h: any,
    a: [int64; 14],
    f: () -> unit,
    x: atomic::Int64,
}

//x:noinline
export function (T).m(_: any) {
}

export type W = [int64; 2]

//x:noinline
export function (W).done() {
}

export function f(l: any) -> [&integer; 3] {
    let w: W = W::zero()
    let x: [&integer; 3] = ([&integer; 3])::zero()
    let t = T { h: S { l: l } }
    concurrently { function() {
        t.m(l)
        w.done()
    }() }
    return x
}
