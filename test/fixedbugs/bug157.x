// compile
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug157.x
module main

function f() {
}

function main() {
    let x = 0
    when x is {
        0 => {
            f()
        }
        _ => {
            f()
        }
    }
    when x is {
        0 => {
            f()
        }
        _ => {
            f()
        }
    }
}
