// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/internal/http2/synctest_test.go
module http2_test

import testing
import testing.synctest

// synctest_subtest starts a subtest and runs f in a synctest bubble within it.
function synctest_subtest(mutable t: &testing::T, name: string, f: (&testing::T) -> unit) {
    t.common.helper()
    t.run(name, function(t: &testing::T) {
        synctest::test(t, f)
    })
}
