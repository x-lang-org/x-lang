// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/sort/slice.go
module sort

import internal.reflectlite
import math.bits

// slice sorts the slice x given the provided less function.
// It panics if x is not a slice.
// The sort is not guaranteed to be stable: equal elements
// may be reversed from their original order.
// For a stable sort, use `slice_stable`.
// The less function must satisfy the same requirements as
// the Interface type's Less method.
// Note: in many situations, the newer `slices::sort_func` function is more
// ergonomic and runs faster.
export function slice(x: any, less: (integer, integer) -> boolean) {
    let rv = reflectlite::value_of(x)
    let swap = reflectlite::swapper(x)
    let length = rv.len()
    let limit = bits::len(length as uint)
    pdqsort_func(LessSwap { less: less, swap: swap }, 0, length, limit)
}

// slice_stable sorts the slice x using the provided less
// function, keeping equal elements in their original order.
// It panics if x is not a slice.
// The less function must satisfy the same requirements as
// the Interface type's Less method.
// Note: in many situations, the newer `slices::sort_stable_func` function is more
// ergonomic and runs faster.
export function slice_stable(x: any, less: (integer, integer) -> boolean) {
    let rv = reflectlite::value_of(x)
    let swap = reflectlite::swapper(x)
    stable_func(LessSwap { less: less, swap: swap }, rv.len())
}

// slice_is_sorted reports whether the slice x is sorted according to the provided less function.
// It panics if x is not a slice.
// Note: in many situations, the newer `slices::is_sorted_func` function is more
// ergonomic and runs faster.
export function slice_is_sorted(x: any, less: (integer, integer) -> boolean) -> boolean {
    let rv = reflectlite::value_of(x)
    let n = rv.len()
    {
        let mutable i = n - 1
        while i > 0 {
            if less(i, i - 1) {
                return false
            }
            i -= 1
        }
    }
    return true
}
