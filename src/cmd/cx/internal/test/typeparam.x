// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/cmd/cx/internal/test/typeparam.x
module cxtest

import "C" as c

function generic<T, U>(t: T, u: U) {
}

function use_generic() {
    const ZERO: c::Size_t = 0
    generic(ZERO, ZERO)
    generic<c::Size_t, c::Size_t>(0, 0)
}
