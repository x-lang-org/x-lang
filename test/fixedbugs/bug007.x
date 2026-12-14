// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug007.x
module main

export struct Point {
    x: float,
    y: float,
}

export type Polar = Point

function main() {
}
