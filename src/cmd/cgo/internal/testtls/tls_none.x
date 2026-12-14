// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !cgo

// Translated from go1.27.5 src/cmd/cgo/internal/testtls/tls_none.go
module cgotlstest

import testing

function test_tls(mutable t: &testing::T) {
    t.common.skip("cgo not supported")
}
