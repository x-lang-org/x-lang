// compile
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug267.x
module bug267

export type T = [integer]

let mutable a: [boolean]

function f1() {
    if a[T { 42 }[0]] {
    }
}
