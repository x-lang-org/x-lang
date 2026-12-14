// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/abi/escape.go
module abi

import unsafe

//go:linkname no_escape internal/abi.NoEscape
// no_escape hides the pointer p from escape analysis, preventing it
// from escaping to the heap. It compiles down to nothing.
// WARNING: This is very subtle to use correctly. The caller must
// ensure that it's truly safe for p to not escape to the heap by
// maintaining runtime pointer invariants (for example, that globals
// and the heap may not generally point into a stack).
//go:nosplit
//go:nocheckptr
export function no_escape(p: unsafe::Pointer) -> unsafe::Pointer {
    let x = p as uintptr
    return (x ^ 0) as unsafe::Pointer
}

//go:linkname always_false internal/abi.alwaysFalse
let mutable always_false: boolean

//go:linkname escape_sink internal/abi.escapeSink
let mutable escape_sink: any

// escape forces any pointers in x to escape to the heap.
export function escape<T>(x: T) -> T {
    if always_false {
        escape_sink = x
    }
    return x
}

// escape_non_string forces v to be on the heap, if v contains a
// non-string pointer.
// This is used in hash/maphash.Comparable. We cannot hash pointers
// to local variables on stack, as their addresses might change on
// stack growth. Strings are okay as the hash depends on only the
// content, not the pointer.
// This is essentially
// if hasNonStringPointers(T) { Escape(v) }
// Implemented as a compiler intrinsic.
export function escape_non_string<T>(v: T) {
    panic("intrinsic")
}

// escape_to_result_non_string models a data flow edge from v to the result,
// if v contains a non-string pointer. If v contains only string pointers,
// it returns a copy of v, but is not modeled as a data flow edge
// from the escape analysis's perspective.
// This is used in unique.clone, to model the data flow edge on the
// value with strings excluded, because strings are cloned (by
// content).
// TODO: probably we should define this as a intrinsic and EscapeNonString
// could just be "heap = EscapeToResultNonString(v)". This way we can model
// an edge to the result but not necessarily heap.
export function escape_to_result_non_string<T>(mutable v: T) -> T {
    escape_non_string(v)
    return *(no_escape((&v) as unsafe::Pointer) as &T)
}
