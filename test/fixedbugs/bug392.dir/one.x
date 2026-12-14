// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Functions that the inliner exported incorrectly.

// X 0.0.1 — test/fixedbugs/bug392.dir/one.x
module one

export type T = integer

// Issue 2678
export function f1(t: &T) -> boolean {
    return t == nil
}

// Issue 2682.
export function f2(c: Channel<integer>) -> boolean {
    return c == nil as Channel<integer>
}

// Use of single named return value.
export function f3() -> [integer] {
    let ret: [integer] = nil
    return ret.appending(1)
}

// Call of inlined method with blank receiver.
export function (&T).m() -> integer {
    return 1
}

export function (mutable t: &T).mm() -> integer {
    return t.m()
}

// One more like issue 2678
export struct S {
    x: integer,
    y: integer,
}

export type U = [S]

export function f4(s: integer) -> U {
    return [S { x: s, y: s }]
}

export function f5() -> [&S] {
    return [&S { x: 1, y: 2 }, &S { x: 3, y: 4 }]
}

export function f6(s: integer) -> &U {
    return &U { S { x: s, y: s } }
}

export struct PB {
    x: integer,
}

export function (mutable t: &PB).reset() {
    *t = PB {}
}
