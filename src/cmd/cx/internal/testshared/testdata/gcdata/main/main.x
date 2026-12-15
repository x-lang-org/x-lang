// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Test that GC data is generated correctly for global
// variables with types defined in a shared library.
// See issue 39927.

// This test run under GODEBUG=clobberfree=1. The check
// *x[i] == 12345 depends on this debug mode to clobber
// the value if the object is freed prematurely.

module main

import fmt
import runtime
import testshared.gcdata.p

let mutable x: p::T

function main() {
    for i in 0..<x.length() {
        x[i] = new(integer)
        *x[i] = 12345
    }
    runtime::gc()
    runtime::gc()
    runtime::gc()
    for i_1 in 0..<x.length() {
        if *x[i_1] != 12345 {
            fmt::printf("x[%d] == %d, want 12345\n", i_1, *x[i_1])
            panic("FAIL")
        }
    }
}
