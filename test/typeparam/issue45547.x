// compile
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue45547.x
module p

function f<T>() -> (T, T) {
    let f: T = T::zero()
    let g: T = T::zero()
    return (f, g)
}

function g() {
    let (_, _) = f<integer>()
}
