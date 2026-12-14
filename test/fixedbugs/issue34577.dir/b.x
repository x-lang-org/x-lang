// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue34577.dir/b.x
module b

import "./a"

export struct B {
    s: string,
}

export function (b: B).func(x: a::A) -> a::A {
    return a::w(x, K, b)
}

type Ktype = integer

const K: Ktype = 0

export function func2() -> a::AI {
    return a::acc
}
