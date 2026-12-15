// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !cx

// X 0.0.3 — src/cmd/cx/internal/testtls/tls_none.x
module cxtlstest

import testing

function test_tls(mutable t: &testing::T) {
    t.skip("cx not supported")
}
