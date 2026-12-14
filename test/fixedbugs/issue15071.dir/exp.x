// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue15071.dir/exp.x
module exp

export function exported(x: integer) -> integer {
    return inlined(x)
}

function inlined(x: integer) -> integer {
    let mutable y = 0
    when {
        x > 0 => {
            y += 5
            return 0 + y
        }
        x < 1 => {
            y += 6
            {
                y += 7
                return 2 + y
            }
        }
        _ => {
            y += 7
            return 2 + y
        }
    }
}
