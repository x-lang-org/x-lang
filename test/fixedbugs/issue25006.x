// compile
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue25006.x
module p

function spin() {
    let mutable i: integer = 0
    let mutable b: boolean = false
    when 1 is {
        0 => {
            i = 1
        }
    }
    when 1 is {
        i => {
        }
        _ => {
            i = 1
            b = not b and b and not b and b
        }
    }
    when false is {
        false => {
            i = 3 + -i
            when 0 is {
                1 - i => {
                }
            }
        }
    }
}
