// errorcheck
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue49814.x
module main

// "must be integer" error is for 32-bit architectures
export type V = [byte; 1 << 50]

export let mutable x: [byte; 1 << 50]

function main() {
}
