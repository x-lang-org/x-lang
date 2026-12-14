// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/runtime/numcpu_freebsd_test.x
module runtime_test

import testing
import unsafe as _

//x:linkname test_free_bsd_num_cpu runtime.TestFreeBSDNumCPU
export function test_free_bsd_num_cpu(mutable t: &testing::T) {
    let got = run_test_prog(t, "testprog", "FreeBSDNumCPU")
    let want = "OK\n"
    if got != want {
        t.fatalf("expected %q, but got:\n%s", want, got)
    }
}
