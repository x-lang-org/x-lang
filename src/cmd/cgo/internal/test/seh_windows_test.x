// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build cgo && windows

// Translated from go1.27.5 src/cmd/cgo/internal/test/seh_windows_test.go
module cgotest

import testing

export function test_callback_callers_seh(t: &testing::T) {
    test_callback_callers_seh(t)
}
