// compile
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue63955.x
module j

function f(try: () -> integer, should_inc: () -> boolean, n_1: (integer) -> integer) {
    let mutable n: integer = 0
    label 'loop:
    {
        let v = try()
        if v == 42 or v == 1337 {
            if n < 30 {
                if should_inc() {
                    n += 1
                    jump 'loop
                }
                n = n_1(n)
                jump 'loop
            }
        }
    }
}
