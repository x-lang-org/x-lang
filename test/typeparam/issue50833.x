// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue50833.x
module main

export struct S {
    f: integer,
}

export type PS = &S

function a() -> [&S] {
    return [&S { f: 1 }]
}

function b() -> [PS] {
    return [PS { f: 1 }]
}

function c<P: &S>() -> [P] {
    return [P { f: 1 }]
}

function d<P: PS>() -> [P] {
    return [P { f: 1 }]
}

function main() {
    c<&S>()
    d<PS>()
}
