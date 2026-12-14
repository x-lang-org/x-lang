// errorcheck -0 -d=ssa/intrinsics/debug
//x:build amd64 || arm64 || loong64 || mips || mipsle || mips64 || mips64le || ppc64 || ppc64le || riscv64 || s390x
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/intrinsic_atomic.x
module main

import sync.atomic

let mutable x: uint32

function atomics() {
    _ = atomic::load_uint32(&x)
    atomic::store_uint32(&x, 1)
    atomic::add_uint32(&x, 1)
    atomic::swap_uint32(&x, 1)
    atomic::compare_and_swap_uint32(&x, 1, 2)
}
