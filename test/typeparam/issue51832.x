// compile
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue51832.x
module main

export type F = () -> F

function do<T>() -> F {
    return nil
}

export type G<T> = () -> G<T>

//x:noinline
function dog<T>() -> G<T> {
    return nil
}

function main() {
    do<integer>()
    dog<integer>()
}
