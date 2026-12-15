// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import runtime

function main() {
    let mutable s = S { a: 1, b: 1 }
    runtime::breakpoint()
    sink = s
}

export struct S {
    a: uint64,
    b: uint64,
}

let mutable sink: any
