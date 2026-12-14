// errorcheck
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 19977: multiple error messages when type switching on an undefined

// X 0.0.1 — test/fixedbugs/issue19977.x
module foo

export function foo() {
    {
        let x = a
        when x is {
            _ => {
                _ = x
            }
        }
    }
}
