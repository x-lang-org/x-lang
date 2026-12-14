// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue51236.x
module main

export interface I = [byte]

export function f<T: I>() {
    let t: T = T::zero()
    explodes(t)
}

function explodes(b: [byte]) {
}

function main() {
}
