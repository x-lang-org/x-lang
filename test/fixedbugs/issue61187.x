// compile
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue61187.x
module main

import fmt
import reflect
import unsafe

let slice: [byte] = ['H', 'e', 'l', 'l', 'o', ',']

function main() {
    let ptr = ((&slice) as unsafe::Pointer as uintptr) + 100
    let mutable header = ptr as unsafe::Pointer as &reflect::SliceHeader
    header.data += 1
    fmt::printf("%d %d\n", slice.capacity(), header.cap)
}
