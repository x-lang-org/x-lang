// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/cmd/cgo/internal/test/cgo_stubs_android_test.x
module cgotest

import testing

// Stubs for tests that fails to build on Android
function test6997_inner(t: &testing::T) {
}

function test8694_inner(t: &testing::T) {
}

function test_sigaltstack_inner(t: &testing::T) {
}
