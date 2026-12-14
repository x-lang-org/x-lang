// errorcheck -0 -m -l
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test escape analysis for unsafe.Pointer rules.

// X 0.0.1 — test/escape_unsafe.x
module escape

import reflect
import unsafe

function convert(p: &float) -> &uint64 {
    return p as unsafe::Pointer as &uint64
}

function arith_add() -> unsafe::Pointer {
    let mutable x: [byte; 2] = ([byte; 2])::zero()
    return (((&x[0]) as unsafe::Pointer as uintptr) + 1) as unsafe::Pointer
}

function arith_sub() -> unsafe::Pointer {
    let mutable x: [byte; 2] = ([byte; 2])::zero()
    return (((&x[1]) as unsafe::Pointer as uintptr) - 1) as unsafe::Pointer
}

function arith_mask() -> unsafe::Pointer {
    let mutable x: [byte; 2] = ([byte; 2])::zero()
    return (((&x[1]) as unsafe::Pointer as uintptr) & ~(1 as uintptr)) as unsafe::Pointer
}

// BAD: should be "leaking param: p to result ~r0 level=0$"
function value_pointer(p: &integer) -> unsafe::Pointer {
    return reflect::value_of(p).pointer() as unsafe::Pointer
}

// BAD: should be "leaking param: p to result ~r0 level=0$"
function value_unsafe_addr(p: &integer) -> unsafe::Pointer {
    return reflect::value_of(p).elem().unsafe_addr() as unsafe::Pointer
}

function from_slice_data(mutable s: [integer]) -> unsafe::Pointer {
    return ((&s) as unsafe::Pointer as &reflect::SliceHeader).data as unsafe::Pointer
}

function from_string_data(mutable s: string) -> unsafe::Pointer {
    return ((&s) as unsafe::Pointer as &reflect::StringHeader).data as unsafe::Pointer
}

function to_slice_data(s: &[integer], p: unsafe::Pointer) {
    (s as unsafe::Pointer as &reflect::SliceHeader).data = p as uintptr
}

function to_string_data(s: &string, p: unsafe::Pointer) {
    (s as unsafe::Pointer as &reflect::StringHeader).data = p as uintptr
}
