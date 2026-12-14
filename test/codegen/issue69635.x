// asmcheck
// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/issue69635.x
module codegen

function calc(a: uint64) -> uint64 {
    let v = (a >> 20) & 0x7f
    return v << 3
}
