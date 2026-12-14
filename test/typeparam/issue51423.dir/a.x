// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue51423.dir/a.x
module a

export type Comparator<T> = (T, T) -> integer

export function compare_int<T: integer>(a: T, b: T) -> integer {
    if a < b {
        return -1
    }
    if a == b {
        return 0
    }
    return 1
}
