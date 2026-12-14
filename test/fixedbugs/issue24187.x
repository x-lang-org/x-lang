// run
//x:build amd64p32
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue24187.x
module main

import bytes
import fmt
import unsafe

function main() {
    let mutable b = ([byte])::with_length(128)
    for i in 0..<b.length() {
        b[i] = 1
    }
    if bytes::index_byte(b, 0) != -1 {
        panic("found 0")
    }
    for i in 0..<b.length() {
        b[i] = 0
        let mutable c = b
        *((((&c) as unsafe::Pointer as uintptr) + unsafe::sizeof(0 as uintptr)) as unsafe::Pointer as &integer) = (1 << 31) - 1
        if bytes::index_byte(c, 0) != i {
            panic(fmt::sprintf("missing 0 at %d\n", i))
        }
        b[i] = 1
    }
}
