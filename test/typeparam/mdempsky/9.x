// compile
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/mdempsky/9.x
module a

function f<V>() -> [V] {
    return [*(&V::zero())]
}

function g() {
    f<integer>()
}
