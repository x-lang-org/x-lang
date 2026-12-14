// errorcheck
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 6500: missing error when fallthrough appears in a block.

// X 0.0.1 — test/fixedbugs/issue6500.x
module main

function main() {
    let x: integer = 0
    when x is {
        0 => {
            {
            }
        }
        1 => {
            {
                when x is {
                    2 => {
                    }
                    3 => {
                    }
                }
            }
        }
        _ => {
        }
    }
}
