// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/cmd/cgo/internal/test/issue26430/b.x
module a

import "C" as c

export function f2(mutable p: &c::ST) {
    p.f = 1
}
