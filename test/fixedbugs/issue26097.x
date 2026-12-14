// run
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue26097.x
module main

//x:noinline
function cmov_clobber_ax64(v1: int64, v2: int64, x1: float, x2: float) -> int64 {
    let mutable r = v1
    if x1 == x2 {
        r = v2
    }
    return r
}

//x:noinline
function cmov_clobber_ax32(v1: int32, v2: int32, x1: float, x2: float) -> int32 {
    let mutable r = v1
    if x1 == x2 {
        r = v2
    }
    return r
}

//x:noinline
function cmov_clobber_ax16(v1: int16, v2: int16, x1: float, x2: float) -> int16 {
    let mutable r = v1
    if x1 == x2 {
        r = v2
    }
    return r
}

function main() {
    if cmov_clobber_ax16(1, 2, 4.0, 5.0) != 1 {
        panic("CMOVQEQF causes incorrect code")
    }
    if cmov_clobber_ax32(1, 2, 4.0, 5.0) != 1 {
        panic("CMOVQEQF causes incorrect code")
    }
    if cmov_clobber_ax64(1, 2, 4.0, 5.0) != 1 {
        panic("CMOVQEQF causes incorrect code")
    }
}
