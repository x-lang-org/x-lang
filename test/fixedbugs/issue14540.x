// errorcheck
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue14540.x
module p

function f(x: integer) {
    when x is {
        0 => {
            {
            }
        }
        1 => {
            {
            }
        }
        2 => {
        }
    }
}
