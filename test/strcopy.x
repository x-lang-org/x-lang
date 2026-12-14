// run
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that string([]byte(string)) makes a copy and doesn't reduce to
// nothing. (Issue 25834)

// X 0.0.1 — test/strcopy.x
module main

import reflect
import unsafe

function main() {
    let buf = ([byte])::with_length(2 << 10)
    let large = buf as string
    let mutable sub = large[10..<12]
    let mutable subcopy = sub as [byte] as string
    let subh = *((&sub) as unsafe::Pointer as &reflect::StringHeader)
    let subcopyh = *((&subcopy) as unsafe::Pointer as &reflect::StringHeader)
    if subh.data == subcopyh.data {
        panic("sub and subcopy have the same underlying array")
    }
}
