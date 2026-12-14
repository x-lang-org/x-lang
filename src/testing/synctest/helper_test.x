// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/testing/synctest/helper_test.go
module synctest_test

import testing

// helper_log is a t.Helper which logs.
// Since it is a helper, the log prefix should contain
// the caller's file, not helper_test.go.
function helper_log(mutable t: &testing::T, s: string) {
    t.common.helper()
    t.common.log(s)
}
