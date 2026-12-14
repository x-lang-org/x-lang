// compile
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue57846.x
module main

export function float64_d3(list: [[[float]]], value: float) -> integer {
    let mutable value_count = 0
    for list_value in list {
        value_count += float64_d2(list_value, value)
    }
    return value_count
}

export function float64_val(list: [float], value: float) -> integer {
    let mutable value_count = 0
    for list_value in list {
        if list_value == value {
            value_count += 1
        }
    }
    return value_count
}

export function float64_d2(list: [[float]], value: float) -> integer {
    let mutable value_count = 0
    for list_value in list {
        value_count += float64_val(list_value, value)
    }
    return value_count
}
