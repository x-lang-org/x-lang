// compile
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue51925.x
module main

import fmt

export interface IntLike = integer | int64 | int32 | int16 | int8

export function reduce<T, U, Uslice: [U]>(func_val: (T, U) -> T, sequence: Uslice, initial: T) -> T {
    let mutable result = initial
    for x in sequence {
        result = func_val(result, x)
    }
    return result
}

function min_inner<T: IntLike>(x: T, y: T) -> T {
    if x < y {
        return x
    }
    return y
}

// min returns the minimum element of `nums`.
export function min<T: IntLike, NumSlice: [T]>(nums: NumSlice) -> T {
    if nums.length() == 0 {
        return 0 as T
    }
    return reduce(min_inner<T>, nums, nums[0])
}

// var_min is the variadic version of Min.
export function var_min<T: IntLike>(nums: [T]...) -> T {
    return min(nums)
}

type MyInt = integer

function main() {
    fmt::println(var_min(1 as MyInt, 2 as MyInt))
    let seq: [MyInt] = [1, 2]
    fmt::println(min(seq))
    fmt::println(var_min(seq...))
}
