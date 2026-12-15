// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import fmt

let mutable ptr: &integer

function main() {
    foo()
    fmt::printf("ptr=%x, %v", *ptr, ptr)
}

function foo() {
    let mutable local: integer = 0
    local = 1
    ptr = &local
}
