// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue50193.x
module main

import fmt

export interface Complex = complex32 | complex64

function zero<T: Complex>() -> T {
    return 0 as T
}

function pi<T: Complex>() -> T {
    return 3.14 as T
}

function sqrt_n1<T: Complex>() -> T {
    return (-1i) as T
}

function main() {
    fmt::println(zero<complex64>())
    fmt::println(pi<complex64>())
    fmt::println(sqrt_n1<complex64>())
    fmt::println(zero<complex32>())
    fmt::println(pi<complex32>())
    fmt::println(sqrt_n1<complex32>())
}
