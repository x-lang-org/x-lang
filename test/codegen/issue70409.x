// asmcheck -gcflags=-d=ssa/check/on
// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/issue70409.x
module codegen

// amd64:-"MOVQ"
function foo(v: uint64) -> [byte; 8] {
    let mutable b: [byte; 8] = ([byte; 8])::zero()
    b[0] = v as byte
    b[1] = (v >> 8) as byte
    b[2] = (v >> 16) as byte
    b[3] = (v >> 24) as byte
    b[4] = (v >> 32) as byte
    b[5] = (v >> 40) as byte
    b[6] = (v >> 48) as byte
    b[7] = (v >> 56) as byte
    return b
}
