// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/minimp.dir/a.x
module a

export interface Ordered = integer | int64 | float | string

export function min<T: Ordered>(x: T, y: T) -> T {
    if x < y {
        return x
    }
    return y
}
