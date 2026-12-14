// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue50121b.dir/a.x
module a

export interface IntegerValue = integer | int8 | int16 | int32 | int64 | uint | uint8 | uint16 | uint32 | uint64 | uintptr

export struct Builder<T: IntegerValue> {}

export function (r: Builder<T>).new() -> T {
    return 42 as T
}
