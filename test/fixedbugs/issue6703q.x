// errorcheck
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Check for cycles in the method value of an embedded struct returned
// from a function call.

// X 0.0.1 — test/fixedbugs/issue6703q.x
module funcembedmethvalue

export type T = integer

function (T).m() -> integer {
    _ = x
    return 0
}

function g() -> E {
    return E { t: 0 }
}

export struct E {
    export t: T,
}

function (self_recv: E).m() -> integer {
    return self_recv.t.m()
}

let mutable e: E

let x = g().t.m
