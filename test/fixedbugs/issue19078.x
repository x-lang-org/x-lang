// run
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 19078: liveness & zero-initialization of results
// when there is a defer.

// X 0.0.1 — test/fixedbugs/issue19078.x
module main

import unsafe

function main() {
    let mutable p = &([byte; 48])::zero()
    sink = &p
    let mutable u = p as unsafe::Pointer as uintptr
    u = (u >> 13) << 13
    u += (1 << 13) - 1
    {
        let mutable i = 0
        while i < 1000000 {
            _ = identity(u)
            _ = live_return_slot(nil)
            i += 1
        }
    }
}

//x:noinline
function live_return_slot(mutable x: &integer) -> &integer {
    defer function() {
    }()
    sink = &x
    return x
}

//x:noinline
function identity(x: uintptr) -> uintptr {
    return x
}

let mutable sink: any
