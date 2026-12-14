// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build darwin

// Translated from go1.27.5 src/cmd/cgo/internal/test/issue76023.go
module cgotest

import "C" as c
import testing

function issue76023(mutable t: &testing::T) {
    let r = c::issue76023()
    if r != 0 {
        t.common.error("found __gotest_cgo_null_api")
    }
}
