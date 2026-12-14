// errorcheck -0 -m -l
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test escape analysis for internal/runtime/atomic.

// X 0.0.1 — test/escape_runtime_atomic.x
module escape

import internal.runtime.atomic
import unsafe

// BAD: should always be "leaking param: addr to result ~r0 level=1$".
export function loadp(addr: unsafe::Pointer) -> unsafe::Pointer {
    return atomic::loadp(addr)
}

let mutable ptr: unsafe::Pointer

export function storep() {
    let mutable x: integer = 0
    atomic::storep_no_wb((&ptr) as unsafe::Pointer, (&x) as unsafe::Pointer)
}

export function casp1() {
    let x = &integer::zero()
    let mutable y: integer = 0
    atomic::casp1(&ptr, x as unsafe::Pointer, (&y) as unsafe::Pointer)
}
