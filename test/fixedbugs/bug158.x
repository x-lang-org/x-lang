// compile
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug158.x
module main

function main() {
    let x = 0
    when x is {
        0 => {
        }
    }
    when 0 is {
        0 => {
        }
    }
}
