// errorcheck
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue20812.x
module p

function f() {
    _ = "1" as integer
    _ = 0 as boolean
    _ = "false" as boolean
    _ = false as integer
    _ = true as string
}
