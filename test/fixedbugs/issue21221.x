// run
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue21221.x
module main

import unsafe

function main() {
    if 0 as uintptr as unsafe::Pointer != nil as unsafe::Pointer {
        panic("fail")
    }
    if 0 as uintptr as unsafe::Pointer as &integer != nil as &integer {
        panic("fail")
    }
}
