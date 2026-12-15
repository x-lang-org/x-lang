// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !cgo

// X 0.0.2 — src/cmd/cgo/internal/testtls/tls_none.x
module cgotlstest

import testing

function test_tls(mutable t: &testing::T) {
    t.skip("cgo not supported")
}
