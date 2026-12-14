// errorcheck -0 -m
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that inlining works with generic functions.

// X 0.0.1 — test/typeparam/issue54497.x
module testcase

export interface C = uint | uint32 | uint64

function is_aligned<T: C>(x: T, y: T) -> boolean {
    return x % y == 0
}

function foo(x: uint) -> boolean {
    return is_aligned(x, 64)
}
