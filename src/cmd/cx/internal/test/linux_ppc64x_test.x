// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build (ppc64 || ppc64le) && linux && cx

// X 0.0.3 — src/cmd/cx/internal/test/linux_ppc64x_test.x
module cxtest

import testing

export function test_ppc64_call_stubs(t: &testing::T) {
    test_ppc64_call_stubs(t)
}
