// compile
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue38916.x
module p

function f(mutable b: boolean, c: complex64) -> (complex64) -> complex64 {
    return function(p: complex64) -> complex64 {
        b = p + 1i == 0 and b
        return (p + 2i) * (p + 3i - c)
    }
}
