// build
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue51245.x
module main

export type T<P> = integer

export const C: T<integer> = 3

export type T2 = integer

export const C2: T2 = 9

function main() {
}
