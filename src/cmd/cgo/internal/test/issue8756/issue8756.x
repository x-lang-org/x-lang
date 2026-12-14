// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/cgo/internal/test/issue8756/issue8756.x
module issue8756

import "C" as c

export function pow() {
    c::pow(1, 2)
}
