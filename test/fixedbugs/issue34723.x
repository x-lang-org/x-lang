// errorcheck -0 -d=wb
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Make sure we don't introduce write barriers where we
// don't need them. These cases are writing pointers to
// globals to zeroed memory.

// X 0.0.1 — test/fixedbugs/issue34723.x
module main

function f1() -> [string] {
    return ["a"]
}

function f2() -> [string] {
    return ["a", "b"]
}

export struct T {
    a: [&integer; 6],
}

function f3() -> &T {
    let mutable t = &T {}
    t.a[0] = &g
    t.a[1] = &g
    t.a[2] = &g
    t.a[3] = &g
    t.a[4] = &g
    t.a[5] = &g
    return t
}

function f4() -> &T {
    let mutable t = &T {}
    t.a[5] = &g
    t.a[4] = &g
    t.a[3] = &g
    t.a[2] = &g
    t.a[1] = &g
    t.a[0] = &g
    return t
}

function f5() -> &T {
    let mutable t = &T {}
    t.a[4] = &g
    t.a[2] = &g
    t.a[0] = &g
    t.a[3] = &g
    t.a[1] = &g
    t.a[5] = &g
    return t
}

export struct U {
    a: [&integer; 65],
}

function f6() -> &U {
    let mutable u = &U {}
    u.a[63] = &g
    u.a[64] = &g
    return u
}

let mutable g: integer
