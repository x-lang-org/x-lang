// errorcheck -0 -d=ssa/check_bce/debug=1
// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue67329.x
module x

export function found(x: [string]) -> string {
    when x.length() is {
        0 | 1 => {
            return ""
        }
        _ => {
            return x[0]
        }
    }
}

export function not_found(x: [string]) -> string {
    when x.length() is {
        0 => {
            return ""
        }
        1 => {
            return ""
        }
        _ => {
            return x[0]
        }
    }
}
