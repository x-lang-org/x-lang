// compile -d=ssa/check/on
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue42753.x
module main

function f() -> uint32 {
    let s = "\x01"
    let x = -(s[0] as int32)
    return (x as uint32) & 0x7fffffff
}
