// compile
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test escape analysis with shifting constant

// X 0.0.1 — test/fixedbugs/issue32959.x
module main

import unsafe

function main() {
    let l: uint64 = 0
    let p: unsafe::Pointer = nil
    _ = ((p as uintptr) + ((l as uintptr) >> 1)) as unsafe::Pointer
}
