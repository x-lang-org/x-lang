// errorcheck
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue21979.x
module p

function f() {
    _ = "" as boolean
    _ = 1 as boolean
    _ = 1.0 as boolean
    _ = (-4 + 2i) as boolean
    _ = true as string
    _ = (-1) as string
    _ = 1.0 as string
    _ = (-4 + 2i) as string
    _ = "" as integer
    _ = true as integer
    _ = (-1) as integer
    _ = 1 as integer
    _ = 1.0 as integer
    _ = (-4 + 2i) as integer
    _ = "" as uint
    _ = true as uint
    _ = (-1) as uint
    _ = 1 as uint
    _ = 1.0 as uint
    _ = (-4 + 2i) as uint
    _ = "" as float
    _ = true as float
    _ = (-1) as float
    _ = 1 as float
    _ = 1.0 as float
    _ = (-4 + 2i) as float
    _ = "" as complex64
    _ = true as complex64
    _ = (-1) as complex64
    _ = 1 as complex64
    _ = 1.0 as complex64
}
