// compile
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue78297.x
module p

export function g<U>() -> U {
    let u: U = U::zero()
    return u
}

//x:noinline
export function h<U>() -> U {
    let u: U = U::zero()
    return u
}

export function f<T: &[byte; 1]>() {
    _ = g<T>()[..]
    _ = h<T>()[..]
}
