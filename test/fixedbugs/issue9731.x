// compile
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue9731.x
module p

function f(x: any) {
    when x is {
        integer as x => {
            function() {
                _ = x
            }()
        }
        {integer: integer} as x => {
            function() {
                for _ in x.keys() {
                }
            }()
        }
    }
}
