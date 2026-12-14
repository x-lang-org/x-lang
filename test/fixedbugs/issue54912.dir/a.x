// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that inlining a function literal that captures both a type
// switch case variable and another local variable works correctly.

// X 0.0.1 — test/fixedbugs/issue54912.dir/a.x
module a

export function f(mutable p: &integer, x: any) -> () -> unit {
    when x is {
        integer as x => {
            return function() {
                *p += x
            }
        }
    }
    return nil
}
