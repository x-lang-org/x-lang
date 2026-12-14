// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue52117.dir/a.x
module a

export function compare<T: integer | uint>(a: T, b: T) -> integer {
    return 0
}

export struct Slice<T: integer | uint> {}

export function (l: Slice<T>).comparator() -> (T, T) -> integer {
    return compare<T>
}
