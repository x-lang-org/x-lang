// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/runtime/synctest_test.x
module runtime_test

import internal.synctest
import runtime
import testing

export function test_synctest(mutable t: &testing::T) {
    let output = run_test_prog(t, "testsynctest", "")
    let want = "success\n"
    if output != want {
        t.fatalf("output:\n%s\n\nwanted:\n%s", output, want)
    }
}

// test_synctest_assoc_consts verifies that constants defined
// in both runtime and internal/synctest match.
export function test_synctest_assoc_consts(mutable t: &testing::T) {
    if runtime::BUBBLE_ASSOC_UNBUBBLED != synctest::UNBUBBLED or runtime::BUBBLE_ASSOC_CURRENT_BUBBLE != synctest::CURRENT_BUBBLE or runtime::BUBBLE_ASSOC_OTHER_BUBBLE != synctest::OTHER_BUBBLE {
        t.fatal("mismatch: runtime.BubbleAssoc? != synctest.*")
    }
}
