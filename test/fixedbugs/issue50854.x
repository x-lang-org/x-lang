// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue50854.x
module main

//x:noinline
function f(p: int64, x: int64, y: int64) -> boolean {
    return -x <= p and p <= y
}

//x:noinline
function g(p: int32, x: int32, y: int32) -> boolean {
    return -x <= p and p <= y
}

//x:noinline
function h(p: int64, x: int64, y: int64) -> boolean {
    return -(x << 1) <= p and p <= y
}

//x:noinline
function k(p: int32, x: int32, y: int32) -> boolean {
    return -(1 << x) <= p and p <= y
}

//x:noinline
function check(b: boolean) {
    if b {
        return
    }
    panic("FAILURE")
}

function main() {
    check(f(1, -1 << 63, (1 << 63) - 1))
    check(g(1, -1 << 31, (1 << 31) - 1))
    check(h(1, -1 << 62, (1 << 63) - 1))
    check(k(1, 31, (1 << 31) - 1))
}
