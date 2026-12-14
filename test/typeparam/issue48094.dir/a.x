// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue48094.dir/a.x
module a

import unsafe

export function f<T>() -> uintptr {
    let t: T = T::zero()
    return unsafe::sizeof(t)
}

export function g<T>() -> uintptr {
    let t: T = T::zero()
    return unsafe::alignof(t)
}
