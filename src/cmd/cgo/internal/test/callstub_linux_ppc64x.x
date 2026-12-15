// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build (ppc64 || ppc64le) && linux && cgo

// X 0.0.1 — src/cmd/cgo/internal/test/callstub_linux_ppc64x.x
module cgotest

import "C" as c
import testing

function test_ppc64_call_stubs_inner(mutable t: &testing::T) {
    if c::test_ppc64_stubs() != 0 {
        t.skipf("This test requires binutils 2.35 or newer.")
    }
}
