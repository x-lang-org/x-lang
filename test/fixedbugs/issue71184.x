// compile
// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue71184.x
module x

export function f<T: int32>() {
    _ = g<&[T; 0]>()[..]
}

export function g<T>() -> T {
    let v: T = T::zero()
    return v
}
