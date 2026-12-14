// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue50121.dir/a.x
module a

import math.rand

export interface IntegerValue = integer | int8 | int16 | int32 | int64 | uint | uint8 | uint16 | uint32 | uint64 | uintptr

export struct Builder<T: IntegerValue> {}

export function (r: Builder<T>).new() -> T {
    return rand::int_val() as T
}

export let int_builder = Builder<integer> {}

export function build_int() -> integer {
    return int_builder.new()
}
