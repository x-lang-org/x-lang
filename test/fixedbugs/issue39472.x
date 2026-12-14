// compile -N
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue39472.x
module p

function f(mutable x: float) -> boolean {
    x += 1
    return (x != 0) == (x != 0)
}
