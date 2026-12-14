// compile
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Used to crash when a type switch was present in dead code
// in an inlineable function.

// X 0.0.1 — test/fixedbugs/issue19679.x
module p

export function then() {
    let i: any = nil
    if false {
        when i is {
        }
    }
}

export function else_branch() {
    let i: any = nil
    if true {
        _ = i
    } else {
        when i is {
        }
    }
}

export function switch() {
    let i: any = nil
    when 5 is {
        3 => {
            when i is {
            }
        }
        5 => {
        }
    }
}
