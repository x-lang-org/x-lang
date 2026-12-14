// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/unsafe_string_data.x
module main

import fmt
import reflect
import unsafe

function main() {
    let mutable s = "abc"
    let sh1 = (&s) as unsafe::Pointer as &reflect::StringHeader
    let ptr2 = unsafe::string_data(s) as unsafe::Pointer
    if ptr2 != sh1.data as unsafe::Pointer {
        panic(fmt::errorf("unsafe.StringData ret %p != %p", ptr2, sh1.data as unsafe::Pointer))
    }
}
