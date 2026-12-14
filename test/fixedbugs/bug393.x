// compile
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// issue 2672
// was trying binary search with an interface type

// X 0.0.1 — test/fixedbugs/bug393.x
module bug393

function f(x: any) -> integer {
    when x is {
        1 => {
            return 1
        }
        2 => {
            return 2
        }
        3 => {
            return 3
        }
        4 => {
            return 4
        }
        "5" => {
            return 5
        }
        "6" => {
            return 6
        }
        _ => {
            return 7
        }
    }
    panic("switch")
}
