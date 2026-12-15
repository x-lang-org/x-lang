// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module p4

export struct Pair<T1: interface { function m() }, T2: integer> {
    f1: T1,
    f2: T2,
}

export function new_pair<T1: interface { function m() }, T2: integer>(mutable v1: T1, mutable v2: T2) -> Pair<T1, T2> {
    return Pair<T1, T2> { f1: v1, f2: v2 }
}

export function (mutable p: Pair<X1, _>).first() -> X1 {
    return p.f1
}

export function (mutable p: Pair<_, X2>).second() -> X2 {
    return p.f2
}

// Deprecated: Use something else.
export function clone<S: [T], T>(mutable s: S) -> S {
    return (nil as S).extend(s)
}
