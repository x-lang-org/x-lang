// asmcheck
// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/unsafe.x
module codegen

import unsafe

function f(mutable p: unsafe::Pointer, x: uintptr, y: uintptr) -> int64 {
    p = ((p as uintptr) + x + y) as unsafe::Pointer
    return *(p as &int64)
}
