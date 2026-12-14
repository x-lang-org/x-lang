// compile
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 61992, inconsistent 'mem' juggling in expandCalls

// X 0.0.1 — test/fixedbugs/issue61992.x
module p

export struct S1 {
    a: [integer],
    b: [integer],
    c: [integer],
    i: integer,
}

export struct S2 {
    a: [integer],
    b: [integer],
    m: {integer: integer},
}

export function f(i: integer, f: (S1, S2, integer) -> integer) -> integer {
    return f(S1 {}, S2 { m: ({integer: integer})::new() }, 1 << i)
}
