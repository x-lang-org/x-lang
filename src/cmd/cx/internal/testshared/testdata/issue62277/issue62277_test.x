// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module issue62277_test

import testing
import testshared.issue62277.p

export function test_issue62277(mutable t: &testing::T) {
    t.log(p::S)
    t.log(p::T)
}
