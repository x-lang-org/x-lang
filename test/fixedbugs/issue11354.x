// compile
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue11354.x
module main

export type X = integer

let foo = ({integer: X})::new()

let bar = ({integer: [X; 8]})::new()

function main() {
}
