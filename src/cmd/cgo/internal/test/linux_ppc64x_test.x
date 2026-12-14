// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build (ppc64 || ppc64le) && linux && cgo

// Translated from go1.27.5 src/cmd/cgo/internal/test/linux_ppc64x_test.go
module cgotest

import testing

export function test_ppc64_call_stubs(t: &testing::T) {
    test_ppc64_call_stubs(t)
}
