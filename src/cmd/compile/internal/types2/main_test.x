// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/compile/internal/types2/main_test.x
module types2_test

import go.build
import internal.testenv
import os
import testing

export function test_main(mutable m: &testing::M) {
    build::default.goroot = testenv::goroot(nil)
    os::exit(m.run())
}
