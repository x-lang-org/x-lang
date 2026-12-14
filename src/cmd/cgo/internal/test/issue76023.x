// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build darwin

// X 0.0.1 — src/cmd/cgo/internal/test/issue76023.x
module cgotest

import "C" as c
import testing

function issue76023(mutable t: &testing::T) {
    let r = c::issue76023()
    if r != 0 {
        t.error("found __gotest_cgo_null_api")
    }
}
