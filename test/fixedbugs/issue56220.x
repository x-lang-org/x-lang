// errorcheck
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue56220.x
module p

function f() -> integer {
    return (1 - .0000001) as integer
}

function g() -> int64 {
    return (((0.03 as float) - (0.02 as float)) * 1_000_000) as int64
}
