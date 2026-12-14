// compile -d=ssa/check/on
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 36723: fail to compile on PPC64 when SSA check is on.

// X 0.0.1 — test/fixedbugs/issue36723.x
module p

import unsafe

export struct T {
    a: uint8,
    b: uint8,
    c: uint8,
    d: uint8,
    x: [int32; 10],
}

export function f(mutable p: &T, i: uintptr) -> int32 {
    _ = *p
    return *(add((&p.d) as unsafe::Pointer, unsafe::sizeof(p.d) + i * unsafe::sizeof(p.x[0])) as &int32)
}

function add(p: unsafe::Pointer, x: uintptr) -> unsafe::Pointer {
    return ((p as uintptr) + x) as unsafe::Pointer
}
