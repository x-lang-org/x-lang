// errorcheck
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Check for cycles when calling an embedded method expression.

// X 0.0.1 — test/fixedbugs/issue6703h.x
module embedmethexprcall

export type T = integer

function (T).m() -> integer {
    _ = x
    return 0
}

export struct E {
    export t: T,
}

function (self_recv: E).m() -> integer {
    return self_recv.t.m()
}

let x = E::m(E { t: 0 })
