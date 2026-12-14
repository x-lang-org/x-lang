// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !darwin || !cgo || internal

// Translated from go1.27.5 src/cmd/cgo/internal/test/issue21897b.go
module cgotest

import testing

function test21897(mutable t: &testing::T) {
    t.common.skip("test runs only on darwin+cgo")
}
