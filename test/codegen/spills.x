// asmcheck
// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/spills.x
module codegen

function i64(a: int64, b: int64) -> int64 {
    g()
    return a + b
}

function i32(a: int32, b: int32) -> int32 {
    g()
    return a + b
}

function f64(a: float, b: float) -> float {
    g()
    return a + b
}

function f32(a: float32, b: float32) -> float32 {
    g()
    return a + b
}

//x:noinline
function g() {
}
