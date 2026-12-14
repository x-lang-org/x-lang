// compile
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Make sure assembly offsets don't get too large.
// To trigger issue21655, the index offset needs to be small
// enough to fit into an int32 (to get rewritten to an ADDQconst)
// but large enough to overflow an int32 after multiplying by the stride.

// X 0.0.1 — test/fixedbugs/issue21655.x
module main

function f1(a: [int64], i: int64) -> int64 {
    return a[i + (1 << 30)]
}

function f2(a: [int32], i: int64) -> int32 {
    return a[i + (1 << 30)]
}

function f3(a: [int16], i: int64) -> int16 {
    return a[i + (1 << 30)]
}

function f4(a: [int8], i: int64) -> int8 {
    return a[i + (1 << 31)]
}

function f5(a: [float], i: int64) -> float {
    return a[i + (1 << 30)]
}

function f6(a: [float32], i: int64) -> float32 {
    return a[i + (1 << 30)]
}

function f7(ss: [&string], i: integer) -> string {
    const OFFSET = 3 << 29
    if i > OFFSET {
        return *ss[i - OFFSET]
    }
    return ""
}

function f8(ss: [&string], i: integer) -> string {
    const OFFSET = (3 << 29) + 10
    if i > OFFSET {
        return *ss[i - OFFSET]
    }
    return ""
}

function f9(ss: [&string], i: integer) -> string {
    const OFFSET = (3 << 29) - 10
    if i > OFFSET {
        return *ss[i - OFFSET]
    }
    return ""
}
