// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/types2/main_test.go
module types2_test

import go.build
import internal.testenv
import os
import testing

export function test_main(mutable m: &testing::M) {
    build::default.goroot = testenv::goroot(nil)
    os::exit(m.run())
}
