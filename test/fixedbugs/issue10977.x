// compile
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue10977.x
module p

export struct T {}

let t = T {}

let u = t.new()

function x(_: T) -> (integer, integer) {
    return (0, 0)
}

export function (T).new() -> T {
    return T {}
}
