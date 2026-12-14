// errorcheck -0 -l -m
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue27557.x
module p

let mutable sink: any

function f1() {
    let t = T {}
    let f = t.noescape
    f()
}

function f2() {
    let t = T {}
    let f = t.escape
    f()
}

function f3() {
    let t = T {}
    let f = t.returns
    sink = f()
}

export struct T {}

function (t: &T).noescape() {
}

function (t: &T).escape() {
    sink = t
}

function (t: &T).returns() -> &T {
    return t
}

function (t: &T).recursive() {
    sink = t
    let t2 = T {}
    let f = t2.recursive
    f()
}
