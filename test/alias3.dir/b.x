// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/alias3.dir/b.x
module b

import "./a"
import go.build as .

export function f(x: float) -> a::Float64 {
    return x
}

export alias MyContext = Context

export let c: a::Context = default

export struct S {}

export function (S).m1(x: a::IntAlias) -> float {
    return a::float64(x)
}

export function (S).m2() -> Context {
    return default
}
