// compile -d=checkptr
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue34966.x
module p

import unsafe

type Ptr = unsafe::Pointer

function f(p: Ptr) -> &integer {
    return p as &integer
}

function g(p: Ptr) -> Ptr {
    return ((p as uintptr) + 1) as Ptr
}
