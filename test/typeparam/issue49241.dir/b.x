// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue49241.dir/b.x
module b

import "./a"

//x:noinline
export function f() -> any {
    return a::T<integer> {}
}

//x:noinline
export function g() -> any {
    return struct { export x: a::U, export y: a::U } {}
}
