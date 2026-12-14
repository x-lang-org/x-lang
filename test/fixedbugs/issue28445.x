// compile
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue28445.x
module p

let fp = nil as &&float

function f() {
    when fp is {
        &(&float)::zero() => {
            println()
        }
    }
}
