// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/cpuflags_amd64_test.go
module runtime_test

import runtime
import testing
import unsafe as _

//go:linkname test_has_avx runtime.TestHasAVX
export function test_has_avx(mutable t: &testing::T) {
    t.parallel()
    let output = run_test_prog(t, "testprog", "CheckAVX")
    let ok = output == "OK\n"
    if *runtime::x86_has_avx != ok {
        t.fatalf("x86HasAVX: %v, CheckAVX got:\n%s", *runtime::x86_has_avx, output)
    }
}
