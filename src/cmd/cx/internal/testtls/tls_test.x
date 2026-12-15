// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/cmd/cx/internal/testtls/tls_test.x
module cxtlstest

import testing

export function test_tls(t: &testing::T) {
    test_tls_inner(t)
}
