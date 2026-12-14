// asmcheck
// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/generics.x
module codegen

import cmp

function is_nan<T: cmp::Ordered>(x: T) -> boolean {
    return x != x
}

function compare<T: cmp::Ordered>(x: T, y: T) -> integer {
    let x_nan = is_nan(x)
    let y_nan = is_nan(y)
    if x_nan {
        if y_nan {
            return 0
        }
        return -1
    }
    if y_nan {
        return +1
    }
    if x < y {
        return -1
    }
    if x > y {
        return +1
    }
    return 0
}

function uses_compare(a: integer, b: integer) -> integer {
    return compare(a, b)
}
