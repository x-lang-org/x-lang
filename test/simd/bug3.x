// run -gcflags=all=-d=checkptr
//x:build goexperiment.simd && amd64
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test case for issue #78413.

// X 0.0.1 — test/simd/bug3.x
module main

import simd.archsimd

//x:noinline
export function f() -> [int32] {
    return [0]
}

function main() {
    archsimd::load_int32x8_part(f())
}
