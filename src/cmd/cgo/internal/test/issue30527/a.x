// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/cgo/internal/test/issue30527/a.go
module issue30527

import math
import "C" as c

export function g(p: &&c::Char) {
    c::issue30527_f(p, math::MAX_UINT64, 1)
    c::issue30527_f(p, (1 << 64) - 1, Z)
}
