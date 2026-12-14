// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/net/internal/cgotest/empty_test.x
module cgotest

import testing

// Nothing to test here.
// The test is that the package compiles at all.
// See resstate.go.
export function test(t: &testing::T) {
}
