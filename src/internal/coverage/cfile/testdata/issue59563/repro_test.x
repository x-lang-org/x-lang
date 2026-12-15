// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module repro

import testing

export function test_something(mutable t: &testing::T) {
    small()
    {
        let mutable i = 0
        while i < 1001 {
            large(i)
            i += 1
        }
    }
}
