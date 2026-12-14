// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue4370.dir/p1.x
module p1

export type Magic = integer

export struct T {
    x: any,
}

export function (t: &T).m() -> boolean {
    let (_, ok) = try_as<Magic>(t.x)
    return ok
}

export function f(t: &T) {
    println(t)
}
