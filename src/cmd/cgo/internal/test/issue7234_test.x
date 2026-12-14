// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/cgo/internal/test/issue7234_test.go
module cgotest

import testing

let v7234: [string; 1] = ["runtime/cgo"]

export function test7234(mutable t: &testing::T) {
    if v7234[0] != "runtime/cgo" {
        t.common.errorf("bad string constant %q", v7234[0])
    }
}
