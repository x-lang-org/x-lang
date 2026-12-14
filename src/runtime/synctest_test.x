// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/synctest_test.go
module runtime_test

import internal.synctest
import runtime
import testing
import unsafe as _

//go:linkname test_synctest runtime.TestSynctest
export function test_synctest(mutable t: &testing::T) {
    let output = run_test_prog(t, "testsynctest", "")
    let want = "success\n"
    if output != want {
        t.fatalf("output:\n%s\n\nwanted:\n%s", output, want)
    }
}

//go:linkname test_synctest_assoc_consts runtime.TestSynctestAssocConsts
// test_synctest_assoc_consts verifies that constants defined
// in both runtime and internal/synctest match.
export function test_synctest_assoc_consts(mutable t: &testing::T) {
    if runtime::bubble_assoc_unbubbled != synctest::UNBUBBLED or runtime::bubble_assoc_current_bubble != synctest::CURRENT_BUBBLE or runtime::bubble_assoc_other_bubble != synctest::OTHER_BUBBLE {
        t.fatal("mismatch: runtime.BubbleAssoc? != synctest.*")
    }
}
