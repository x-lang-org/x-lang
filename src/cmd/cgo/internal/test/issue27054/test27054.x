// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/cgo/internal/test/issue27054/test27054.x
module issue27054

import "C" as c
import testing

export function test27054(t: &testing::T) {
    _ = 0
    _ = 0
}
