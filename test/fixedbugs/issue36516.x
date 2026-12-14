// run -race
//x:build cgo && linux && amd64
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue36516.x
module main

import fmt
import testing
import unsafe

let mutable buf: [byte; 2]

let x: unsafe::Pointer = (&buf[0]) as unsafe::Pointer

function main() {
    let n = testing::allocs_per_run(1000, function() {
        x = ((x as uintptr) + 1) as unsafe::Pointer
        x = ((x as uintptr) - 1) as unsafe::Pointer
    })
    if n > 0 {
        panic(fmt::sprintf("too many allocations; want 0 got %f", n))
    }
}
