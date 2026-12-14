// compile
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 45344: expand_calls does not handle direct interface
// typed argument well.

// X 0.0.1 — test/fixedbugs/issue45344.x
module p

import unsafe as _

export struct T {
    a: {integer: integer},
}

export function f(t: T) {
    g(t)
}

//x:linkname g main.G
export extern function g(_: [any]...)
