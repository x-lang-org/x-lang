// asmcheck
// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/issue68845.x
module codegen

export struct T1 {
    x: string,
}

function f1() -> &T1 {
    return &T1 {}
}

export struct T2 {
    x: string,
    y: string,
}

function f2() -> &T2 {
    return &T2 {}
}

export struct T3 {
    x: complex64,
}

function f3() -> &T3 {
    return &T3 {}
}

export struct T4 {
    x: [byte],
}

function f4() -> &T4 {
    return &T4 {}
}

export struct T5 {
    x: any,
}

function f5() -> &T5 {
    return &T5 {}
}
