// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/cmd/cx/internal/test/issue7234_test.x
module cxtest

import testing

let v7234 = ([string; 1]) { "runtime/cx" }

export function test7234(mutable t: &testing::T) {
    if v7234[0] != "runtime/cx" {
        t.errorf("bad string constant %q", v7234[0])
    }
}
