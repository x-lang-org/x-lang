// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue53702.x
module main

export struct Elem {}

export function (&Elem).wait(callback: () -> unit) {
}

export struct Base {
    elem: [&Elem; 8],
}

let g_val = 1

export function (s: &Base).do() -> &integer {
    let mutable resp = &g_val
    for e in s.elem {
        e.wait(function() {
            *resp = 0
        })
    }
    return resp
}

export struct Sub {
    export base: &Base,
}

export function (self_recv: Sub).do() -> &integer {
    return self_recv.base.do()
}

function main() {
    let mutable a = Sub { base: &Base {} }
    let resp = a.base.do()
    if resp != nil and *resp != 1 {
        panic("FAIL")
    }
}
