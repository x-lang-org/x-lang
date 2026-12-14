// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !race

// Translated from go1.27.5 src/regexp/exec2_test.go
module regexp

import testing

// This test is excluded when running under the race detector because
// it is a very expensive test and takes too long.
export function test_re2_exhaustive(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("skipping TestRE2Exhaustive during short test")
    }
    test_re2(t, "testdata/re2-exhaustive.txt.bz2")
}
