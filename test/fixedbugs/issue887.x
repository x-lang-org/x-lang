// compile
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Used to leak registers on 8g.

// X 0.0.1 — test/fixedbugs/issue887.x
module p

function f(x: byte, y: uint64) {
    let mutable r: byte = 0
    when y is {
        1 => {
            r = x << y
        }
        2 => {
            r = x << y
        }
        3 => {
            r = x << y
        }
        4 => {
            r = x << y
        }
        5 => {
            r = x << y
        }
        6 => {
            r = x << y
        }
        7 => {
            r = x << y
        }
        8 => {
            r = x << y
        }
        9 => {
            r = x << y
        }
        10 => {
            r = x << y
        }
    }
    _ = r
}
