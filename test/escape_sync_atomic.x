// errorcheck -0 -m -l
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test escape analysis for sync/atomic.

// X 0.0.1 — test/escape_sync_atomic.x
module escape

import sync.atomic
import unsafe

// BAD: should be "leaking param: addr to result ~r1 level=1$".
export function load_pointer(addr: &unsafe::Pointer) -> unsafe::Pointer {
    return atomic::load_pointer(addr)
}

let mutable ptr: unsafe::Pointer

export function store_pointer() {
    let mutable x: integer = 0
    atomic::store_pointer(&ptr, (&x) as unsafe::Pointer)
}

export function swap_pointer() {
    let mutable x: integer = 0
    atomic::swap_pointer(&ptr, (&x) as unsafe::Pointer)
}

export function compare_and_swap_pointer() {
    let mutable x: integer = 0
    let mutable y: integer = 0
    atomic::compare_and_swap_pointer(&ptr, (&x) as unsafe::Pointer, (&y) as unsafe::Pointer)
}
