// compile
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue53254.x
module main

export interface Interface<T> {}

export function f<T>() -> Interface<T> {
    let i: integer = 0
    return i
}

function main() {
    f<integer>()
}
