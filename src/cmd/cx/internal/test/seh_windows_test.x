// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build cx && windows

// X 0.0.3 — src/cmd/cx/internal/test/seh_windows_test.x
module cxtest

import testing

export function test_callback_callers_seh(t: &testing::T) {
    test_callback_callers_seh(t)
}
