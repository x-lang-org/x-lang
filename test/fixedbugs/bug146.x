// errorcheck
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug146.x
module main

function main() {
    type Slice = [byte]
    let a = ([byte; 1]) { 0 }
    let b = a[0..] as Slice
    let c = a as Slice
    (_, _) = (b, c)
}
