// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build cgo && !windows

// Translated from go1.27.5 src/cmd/cgo/internal/test/cgo_unix_test.go
module cgotest

import testing

export function test_sigaltstack(t: &testing::T) {
    test_sigaltstack(t)
}

export function test_sigprocmask(t: &testing::T) {
    test_sigprocmask(t)
}

export function test18146(t: &testing::T) {
    test18146(t)
}
