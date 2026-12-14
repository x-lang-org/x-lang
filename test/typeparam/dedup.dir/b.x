// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/dedup.dir/b.x
module b

import "./a"

export function b() {
    let mutable x: int64 = 0
    println(a::f(&x, &x))
    let mutable y: int32 = 0
    println(a::f(&y, &y))
}
