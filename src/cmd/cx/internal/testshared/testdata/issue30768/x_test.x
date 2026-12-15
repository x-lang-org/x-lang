// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module issue30768_test

import testing
import testshared.issue30768.issue30768lib

struct S {
    s: issue30768lib::S,
}

export function test30768(mutable t: &testing::T) {
    t.log(S {})
}
