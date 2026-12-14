// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/exec/internal/fdtest/exists_test.go
module fdtest

import os
import runtime
import testing

export function test_exists(mutable t: &testing::T) {
    if runtime::GOOS == "windows" {
        t.common.skip("Exists not implemented for windows")
    }
    if not exists(os::stdout.fd()) {
        t.common.errorf("Exists(%d) got false want true", os::stdout.fd())
    }
}
