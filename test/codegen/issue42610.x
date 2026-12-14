// asmcheck
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Don't allow 0 masks in shift lowering rules on ppc64x.
// See issue 42610.

// X 0.0.1 — test/codegen/issue42610.x
module codegen

function f32(mutable a: [int32], mutable i: uint32) {
    let g = function(p: int32) -> int32 {
        i = (p as uint32) * ((p as uint32) & (i & 1))
        return 1
    }
    a[0] = g(8) >> 1
}

function f(mutable a: [integer], mutable i: uint) {
    let g = function(p: integer) -> integer {
        i = (p as uint) * ((p as uint) & (i & 1))
        return 1
    }
    a[0] = g(8) >> 1
}
