// errorcheck
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 20185: type switching on untyped values (e.g. nil or consts)
// caused an internal compiler error.

// X 0.0.1 — test/fixedbugs/issue20185.x
module p

export function f() {
    {
        let t = nil
        when t is {
            _ => {
                _ = t
            }
        }
    }
}

const X = 1

export function g() {
    when X is {
        _ => {
        }
    }
}
