// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/id.go
module ssa

export type ID = int32

// IdAlloc provides an allocator for unique integers.
struct IdAlloc {
    last: ID,
}

// IdAlloc.get allocates an ID and returns it. IDs are always > 0.
function (mutable a: &IdAlloc).get() -> ID {
    let mutable x = a.last
    x += 1
    if x == (1 << 31) - 1 {
        panic("too many ids for this function")
    }
    a.last = x
    return x
}

// IdAlloc.num returns the maximum ID ever returned + 1.
function (a: &IdAlloc).num() -> integer {
    return (a.last + 1) as integer
}
