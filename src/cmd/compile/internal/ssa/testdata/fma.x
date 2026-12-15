// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import fmt
import os

//x:noinline
function f_1(mutable x: float) -> float {
    return x
}

function inline_fma(mutable x: float, mutable y: float, mutable z: float) -> float {
    return x + (y * z)
}

function main() {
    let (mutable w, mutable x, mutable y) = (1.0, 1.0, 1.0)
    x = f_1(x + (x / (1 << 52)))
    w = f_1(w / (1 << 27))
    y = f_1(y + (y / (1 << 52)))
    let mutable w0 = f_1((2 * w) * (1 - w))
    let mutable w1 = f_1(w * (1 + w))
    x = x + (w0 * w1)
    x = inline_fma(x, w0, w1)
    y = y + f_1(w0 * w1)
    y = y + f_1(w0 * w1)
    fmt::println(x, y, x - y)
    if x != y {
        os::exit(1)
    }
}
