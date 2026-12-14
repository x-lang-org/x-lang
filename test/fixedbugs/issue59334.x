// run -tags=purego -gcflags=all=-d=checkptr
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue59334.x
module main

import crypto.subtle

function main() {
    let dst = ([byte])::with_length(5)
    let src = ([byte])::with_length(5)
    for n in [1024, 2048] {
        let b = ([byte])::with_length(n)
        subtle::xor_bytes(dst, src, b[n - 5..])
    }
}
