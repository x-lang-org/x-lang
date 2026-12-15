// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module race_test

import fmt
import testing

export function test_main(mutable m: &testing::M) {
    m.run()
    fmt::println("ALL TESTS COMPLETE")
}
