// compile
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 48916: expand_calls pass crashes due to a (dead)
// use of an OpInvalid value.

// X 0.0.1 — test/fixedbugs/issue48916.x
module p

export struct T {
    num: int64,
}

function foo(vs: {T: struct {}}, d: T) -> Error {
    let (_, ok) = vs[d]
    if not ok {
        return nil
    }
    when d.num is {
        0 => {
        }
        1 => {
        }
        2 => {
        }
        3 => {
        }
        4 => {
        }
        5 => {
        }
        6 => {
            let num: float = 0.0
            if num != 0 {
                return nil
            }
        }
    }
    return nil
}
