// run -goexperiment fieldtrack
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue47928.x
module main

function main() {
    let i: any = &T {}
    {
        let (_, ok) = try_as<interface { function bad() }>(i)
        if ok {
            panic("FAIL")
        }
    }
}

export struct T {
    export u: U,
}

export function (self_recv: &T).bad() {
    self_recv.u.bad()
}

export struct U {}

//x:nointerface
export function (&U).bad() {
}
