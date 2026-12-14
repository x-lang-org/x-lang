// compile
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue45606.x
module p

function x() {
    function() -> () -> unit {
        return function() {
            let f = function() {
            }
            let g = f
            0
            g()
        }
    }()()
}
