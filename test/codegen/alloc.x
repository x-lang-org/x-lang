// asmcheck
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// These tests check that allocating a 0-size object does not
// introduce a call to runtime.newobject.

// X 0.0.1 — test/codegen/alloc.x
module codegen

function zero_alloc_new1() -> &struct {} {
    return &struct {}
}

function zero_alloc_new2() -> &[integer; 0] {
    return &([integer; 0])::zero()
}

function zero_alloc_slice_lit() -> [integer] {
    return []
}
