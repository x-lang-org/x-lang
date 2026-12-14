// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue24761.dir/a.x
module a

export struct T2 {}

export function (t: &T2).m2(a: float, b: float) {
    variadic(a, b)
}

function variadic(points: [float]...) {
    println(points)
}
